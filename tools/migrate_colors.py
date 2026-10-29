"""One-off: migrate AppTokens colour literals to the AppColors palette.

Replaces `AppTokens.<role>` with `c.<role>`, then walks upward from every
`c.` reference and strips the enclosing `const` keyword — Dart forbids a
const constructor whose argument is a runtime value, and the removal
cascades outward through nested const constructors.

Not a general-purpose refactorer: it assumes the file is well-formed Dart
and that `c` is in scope (added separately), and it only touches the
whitelisted role names. Verify with `flutter analyze` afterwards.
"""
import re
import sys
from pathlib import Path

ROLES = [
    'primarySoft', 'primaryDark', 'primary',
    'redSoft', 'red', 'greenSoft', 'green', 'orangeSoft', 'orange',
    'accentSoft', 'accent', 'bannerFg', 'bannerSub',
    'muted', 'ink', 'border',
    'fieldBg', 'filterBg', 'chipBg', 'iconBtnBg', 'iconBtnFg',
    'thBg', 'thFg', 'timelineLine', 'timelineDot',
    'miniAvatarBg', 'progressBg', 'surfaceSoft', 'purpleSoft',
    'docBackBg', 'docBackFg', 'uploadBorder', 'uploadBg',
    'focusRingSoft', 'focusRing', 'successHalo',
    'welcomeFrom', 'welcomeTo', 'welcomeEyebrow',
    'canvas', 'surface',
]
ROLES.sort(key=len, reverse=True)

OPEN = '([{'
CLOSE = ')]}'


def strip_enclosing_const(lines: list[str], index: int) -> None:
    """Remove the const keyword(s) guarding the value on `lines[index]`."""
    depth = 0
    j = index
    while j >= 0:
        line = lines[j]
        # Right-to-left: a closer means the group opened above us, an opener
        # means we just found the start of the group that contains us.
        for ch in reversed(line):
            if ch in CLOSE:
                depth += 1
            elif ch in OPEN:
                depth -= 1
        if depth < 0:
            if 'const ' in line:
                lines[j] = line.replace('const ', '', 1)
            depth = 0
        elif j == index and 'const ' in line:
            # Same-line form: `const Icon(..., color: c.primary)`.
            head, _, tail = line.partition('c.')
            at = head.rfind('const ')
            if at != -1:
                lines[j] = head[:at] + head[at + 6:] + 'c.' + tail
        if depth == 0 and j < index and 'c.' not in line:
            # Reached the statement boundary without opening a group.
            break
        j -= 1


def migrate(path: Path) -> None:
    src = path.read_text(encoding='utf-8')
    text = src

    for role in ROLES:
        text = re.sub(r'AppTokens\.' + role + r'\b', 'c.' + role, text)
    # phoneBg is the page canvas under a different name.
    text = text.replace('AppTokens.phoneBg', 'c.canvas')

    lines = text.split('\n')

    # Colours.white: a card fill (a decoration with a radius or shadow right
    # after it) vs. ink sitting on a brand fill.
    for i, line in enumerate(lines):
        if 'Colors.white' not in line:
            continue
        window = '\n'.join(lines[i:i + 4])
        if 'borderRadius' in window or 'boxShadow' in window or 'shape:' in window:
            lines[i] = line.replace('Colors.white', 'c.surface')
        else:
            lines[i] = line.replace('Colors.white', 'c.onBrand')

    for i in range(len(lines) - 1, -1, -1):
        if 'c.' in lines[i]:
            strip_enclosing_const(lines, i)

    path.write_text('\n'.join(lines), encoding='utf-8')
    left = path.read_text(encoding='utf-8').count('AppTokens.')
    print(f'{path.name}: {src.count("AppTokens.") - left} refs migrated, {left} AppTokens refs left')


if __name__ == '__main__':
    for arg in sys.argv[1:]:
        migrate(Path(arg))
