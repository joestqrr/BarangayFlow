"""Read-only inspector for assets/lottie/splash.json.

Prints the composition, its layers, fill colours and keyframe times so edits
can be proposed precisely before anything is changed.

    python tools/inspect_splash_json.py
"""
import json
import os

PATH = os.path.join('assets', 'lottie', 'splash.json')


def kf_times(prop):
    if not isinstance(prop, dict):
        return []
    if prop.get('a') == 0:
        return ['static']
    return [round(k.get('t', 0), 1) for k in prop.get('k', [])]


def walk_styles(node, out):
    if isinstance(node, dict):
        if node.get('ty') in ('fl', 'st'):
            colour = node.get('c', {})
            keys = colour.get('k') if isinstance(colour, dict) else None
            values = []
            if isinstance(keys, list):
                for key in keys:
                    if isinstance(key, dict) and 's' in key:
                        values.append([round(v, 4) for v in key['s']])
            out.append({
                'ty': node.get('ty'),
                'nm': node.get('nm'),
                'colour': values,
                'opacity': node.get('o', {}).get('k') if isinstance(node.get('o'), dict) else None,
            })
        for value in node.values():
            walk_styles(value, out)
    elif isinstance(node, list):
        for value in node:
            walk_styles(value, out)


def main():
    with open(PATH, encoding='utf-8') as handle:
        anim = json.load(handle)

    fr = anim['fr']
    print(f"file      {PATH}")
    print(f"size      {anim['w']}x{anim['h']}  fr={fr}  ip={anim['ip']}  op={anim['op']}")
    print(f"duration  {(anim['op'] - anim['ip']) / fr:.2f}s  "
          f"({anim['op'] - anim['ip']:.0f} frames)")
    print(f"layers    {len(anim['layers'])}")

    for i, layer in enumerate(anim['layers']):
        ks = layer.get('ks', {})
        print(f"\n[{i}] ind={layer.get('ind')} ty={layer.get('ty')} "
              f"nm={layer.get('nm')!r} ip={layer.get('ip')} op={layer.get('op')}")
        if layer.get('ty') == 1:
            print(f"     solid colour {layer.get('sc')}")
        print(f"     pos times     {kf_times(ks.get('p'))}")
        print(f"     size/scale    {kf_times(ks.get('s'))}")
        print(f"     opacity times {kf_times(ks.get('o'))}")
        print(f"     rotation      {kf_times(ks.get('r'))}")
        pos = ks.get('p', {}).get('k') if isinstance(ks.get('p'), dict) else None
        if isinstance(pos, list):
            print(f"     positions     {json.dumps(pos)[:220]}")
        styles = []
        if 'shapes' in layer:
            walk_styles(layer['shapes'], styles)
        for style in styles:
            print(f"     {style['ty']} nm={style['nm']!r} colour={style['colour']} "
                  f"opacity={style['opacity']}")


if __name__ == '__main__':
    main()
