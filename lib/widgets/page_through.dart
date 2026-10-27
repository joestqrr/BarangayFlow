// Page-to-page transition that picks its motion from WHERE you navigate:
//
// - main page -> main page (tab / sidebar switches): classic Material
//   "fade through" — the old page fades out fully, the tree swaps, the new
//   page fades in. Directional sliding between sibling tabs felt like the
//   whole app was scrolling sideways, so tabs stay fade-through.
// - anything -> sub-page (request details, requirements form, inbox, review
//   screens): the old page slides left while fading, then the sub-page
//   slides in from the right — a "pushed page" entrance.
// - sub-page -> main page (back): mirrored — the sub-page slides right and
//   the main page settles in from the left.
//
// Like FadeThrough before it, this widget NEVER shows two children at once
// (the AnimatedSwitcher approach crossfaded two mounted pages, which blended
// opaque panels mid-transition and white-screened on real devices). One
// child is always mounted: the outgoing page animates away, the tree swaps
// at the invisible moment, then the incoming page animates in.
import 'package:flutter/material.dart';

const _curve = Curves.easeOutCubic;

/// Which kind of page swap is running.
enum _Motion {
  /// Vertical fade-through (main <-> main).
  fade,

  /// Push: old exits left, new enters from the right.
  forward,

  /// Pop: old exits right, new enters from the left.
  back,
}

class PageThrough extends StatefulWidget {
  const PageThrough({
    super.key,
    required this.child,
    required this.tag,
    this.level = 0,
    this.outDuration = const Duration(milliseconds: 150),
    this.inDuration = const Duration(milliseconds: 260),
    this.fadeDrift = 10.0,
    this.slideDrift = 72.0,
  });

  /// The currently visible page.
  final Widget child;

  /// Changing this (usually view name + ids) animates out and swaps.
  /// Rebuilding with the same tag updates in place — no animation.
  final Object tag;

  /// 0 = top-level page (bottom-nav tab / sidebar item), 1 = sub-page
  /// (details, forms, review screens, inbox). Transitions between two
  /// level-0 pages fade through; anything opening a level-1 page slides
  /// forward, and a level-1 page returning to level 0 slides back.
  final int level;

  final Duration outDuration;
  final Duration inDuration;

  /// Vertical drift in logical pixels for fade-through transitions.
  final double fadeDrift;

  /// Horizontal travel in logical pixels for slide transitions.
  final double slideDrift;

  @override
  State<PageThrough> createState() => _PageThroughState();
}

class _PageThroughState extends State<PageThrough>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: 1.0);

  /// The child still visible while animating out. Null once the tree has
  /// swapped to [widget.child].
  Widget? _outgoing;

  /// Motion chosen when the current swap started (kept for the whole
  /// out -> swap -> in sequence so both halves agree on direction).
  _Motion _motion = _Motion.fade;

  /// Guards against stale callbacks after a newer swap has started.
  int _seq = 0;

  static _Motion _motionFor(int oldLevel, int newLevel) {
    if (oldLevel == 0 && newLevel == 0) return _Motion.fade;
    // Returning up from a sub-page to a main page slides back; opening a
    // sub-page (from a main page or from a deeper sub-page) slides forward.
    return (oldLevel == 1 && newLevel == 0) ? _Motion.back : _Motion.forward;
  }

  @override
  void initState() {
    super.initState();
    _c.value = 1.0;
  }

  @override
  void dispose() {
    _seq++; // drop any pending callback
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PageThrough old) {
    super.didUpdateWidget(old);
    // Same page (e.g. a data refresh): swap nothing, just render the new
    // child so FutureBuilders refetch.
    if (widget.tag == old.tag) return;
    // Already animating out a previous page — one child is on screen and
    // the pending swap targets the newest child, so a second exit would
    // only flicker. Leave the current swap running.
    if (_outgoing != null) return;

    final token = ++_seq;
    setState(() {
      _outgoing = old.child;
      _motion = _motionFor(old.level, widget.level);
      _c.value = 1.0; // start the exit at full opacity
    });
    // Start after this frame commits: launching a controller from inside
    // build gives the ticker a bogus elapsed time on its first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _seq) return;
      _c.duration = widget.outDuration;
      _c.animateTo(0.0, curve: _curve).whenComplete(() => _swapIn(token));
    });
  }

  /// Exit finished: swap the tree while the outgoing page is fully
  /// invisible, then animate the new page in.
  void _swapIn(int token) {
    if (!mounted || token != _seq || _outgoing == null) return;
    setState(() {
      _outgoing = null;
      _c.value = 0.0; // the new page starts hidden
    });
    // Already inside a frame (ticker completion), so the entrance can start
    // now — waiting for another post-frame callback adds a visible blank
    // frame between the two pages.
    if (!mounted || token != _seq) return;
    _c.duration = widget.inDuration;
    _c.animateTo(1.0, curve: _curve);
  }

  @override
  Widget build(BuildContext context) {
    final child = _outgoing ?? widget.child;
    return AnimatedBuilder(
      animation: _c,
      // Passed as `child` so the page itself never rebuilds on a tick —
      // only the three wrappers below do.
      child: child,
      builder: (context, page) {
        // _c.value IS the progress in both phases: 1 -> 0 while leaving,
        // 0 -> 1 while arriving. `gone` is how far the page is from home.
        final t = _c.value.clamp(0.0, 1.0);
        final gone = 1.0 - t;
        // The wrapper types must NEVER change between frames. Returning
        // the bare page when settled (or any other type swap at this
        // position) can't update an element, so Flutter unmounts and
        // remounts the whole page - re-running its initState, refetching
        // data, and dumping scroll position. Mutating fields keeps the
        // subtree mounted.
        final leaving = _outgoing != null;
        late final Offset offset;
        switch (_motion) {
          case _Motion.fade:
            // Old page sinks away as the new one rises into place.
            offset = Offset(0, gone * widget.fadeDrift);
          case _Motion.forward:
            // Leaving: drift left. Arriving: settle in from the right.
            offset = Offset((leaving ? -1 : 1) * gone * widget.slideDrift, 0);
          case _Motion.back:
            // Leaving: drift right. Arriving: settle in from the left.
            offset = Offset((leaving ? 1 : -1) * gone * widget.slideDrift, 0);
        }
        return IgnorePointer(
          ignoring: t < 1.0,
          child: Opacity(
            opacity: t,
            child: Transform.translate(offset: offset, child: page),
          ),
        );
      },
    );
  }
}
