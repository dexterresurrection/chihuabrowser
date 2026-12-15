#!/usr/bin/env python3
"""12 тем оформления набора дизайна → переменные shadcn/Tailwind Chihua (src/styles/skins.css).

Данные — блок <skins> в public/cv/cv-skins.js (копия набора без правок). Для каждой темы:
  поверхность (--background, --popover) — стекло темы, сплошное поверх верха неба: на ней окна ввода, диалоги и
  «рабочие» страницы, без движения за полями; окна (--card) — само стекло; текст и подписи — цвета темы; акцент —
  кнопки и выделение; рамки — первый цвет рамки темы. Проверка: текст и подписи на поверхности и стекле, текст кнопки
  на акценте — не ниже 4.5:1 (WCAG AA), иначе файл не пишется.

    python3 scripts/skins_css.py          # записать src/styles/skins.css
    python3 scripts/skins_css.py --check  # только проверить, что файл совпадает с данными набора
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'public', 'cv', 'cv-skins.js')
OUT = os.path.join(ROOT, 'src', 'styles', 'skins.css')


def skins():
    text = open(SRC, encoding='utf-8').read()
    block = text[text.index('/* <skins> */'):text.index('/* </skins> */')]
    m = re.search(r'var SKINS = (\[.*?\]);', block, re.S)
    return json.loads(m.group(1))


def rgb(h):
    h = h.lstrip('#')
    a = 1.0
    if len(h) == 8:
        a, h = int(h[:2], 16) / 255, h[2:]
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)), a


def over(top, a, under):
    return tuple(round(t * a + u * (1 - a)) for t, u in zip(top, under))


def mix(c1, c2, k):
    """k от c2 в c1."""
    return tuple(round(x * (1 - k) + y * k) for x, y in zip(c1, c2))


def hexc(c):
    return '#%02x%02x%02x' % c


def rgba(c, a):
    return 'rgba(%d, %d, %d, %s)' % (c[0], c[1], c[2], ('%.3f' % a).rstrip('0').rstrip('.'))


def lum(c):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(x) for x in c)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def build():
    out, report, bad = [], [], []
    for s in skins():
        sky0, _ = rgb(s['sky'][0])
        glass, ga = rgb(s['glass'])
        text, _ = rgb(s['text'])
        dim, _ = rgb(s['dim'])
        acc, _ = rgb(s['accent'])
        acc2, _ = rgb(s['accent2'])
        edge, _ = rgb(s['border'][0])
        edge2, _ = rgb(s['border'][-1])
        surface = over(glass, ga, sky0)                 # сплошное стекло (поверх верха неба)
        # окно-стекло над любым местом неба: худший случай по всем цветам неба
        under = [over(glass, ga, rgb(c)[0]) for c in s['sky']]
        glass_on_sky = min(under, key=lambda c: min(contrast(text, c), contrast(dim, c)))
        on_acc = (0x0B, 0x06, 0x16) if s['dark'] else (0xFF, 0xFF, 0xFF)   # как CvSkin.onAccent набора
        alt = (0xFF, 0xFF, 0xFF) if s['dark'] else (0x0B, 0x06, 0x16)
        # текст на кнопке с акцентом: как в наборе, а если не читается — противоположный (тёмный на светлом акценте)
        if contrast(on_acc, acc) < 4.5 and contrast(alt, acc) > contrast(on_acc, acc):
            on_acc = alt
        muted = mix(surface, text, 0.08)
        secondary = mix(surface, acc, 0.14)
        hover = over(acc, 0.2, surface)                 # --accent: выделение строки поверх поверхности
        checks = {
            'текст/поверхность': contrast(text, surface),
            'подписи/поверхность': contrast(dim, surface),
            'текст/стекло': contrast(text, glass_on_sky),
            'подписи/стекло': contrast(dim, glass_on_sky),
            'подписи/приглушённое': contrast(dim, muted),
            'текст/выделение': contrast(text, hover),
            'кнопка/акцент': contrast(on_acc, acc),
        }
        for k, v in checks.items():
            if v < 4.5:
                bad.append(f"{s['id']}: {k} {v:.2f}")
        report.append(s['id'] + ': ' + ', '.join(f'{k} {v:.1f}' for k, v in checks.items()))
        v = {
            '--background': hexc(surface),
            '--foreground': hexc(text),
            '--card': rgba(glass, ga),
            '--card-foreground': hexc(text),
            '--popover': hexc(surface),
            '--popover-foreground': hexc(text),
            '--primary': hexc(acc),
            '--primary-foreground': hexc(on_acc),
            '--secondary': hexc(secondary),
            '--secondary-foreground': hexc(text),
            '--muted': hexc(muted),
            '--muted-foreground': hexc(dim),
            '--accent': rgba(acc, 0.2),
            '--accent-foreground': hexc(text),
            '--border': rgba(edge, 0.5),
            '--input': rgba(edge2, 0.55),
            '--ring': hexc(acc2),
            '--sidebar': hexc(surface),
            '--sidebar-foreground': hexc(text),
            '--sidebar-primary': hexc(acc),
            '--sidebar-primary-foreground': hexc(on_acc),
            '--sidebar-accent': rgba(acc, 0.2),
            '--sidebar-accent-foreground': hexc(text),
            '--sidebar-border': rgba(edge, 0.4),
            '--sidebar-ring': hexc(acc2),
            # своё: сплошная поверхность темы (шапка таблицы, диалоги) и цвета плашек набора (cv-ads, cv-apps)
            '--sk-surface': hexc(surface),
            '--cvp-bg': hexc(surface),
            '--cvp-surface': hexc(surface),
            '--cvp-fg': hexc(text),
            '--cvp-edge': rgba(edge, 0.5),
            '--cvp-accent': hexc(acc),
            '--cvp-on-accent': hexc(on_acc),
        }
        body = ''.join(f'  {k}: {val};\n' for k, val in v.items())
        out.append(f":root.cv-skin.cv-skin-{s['id']} {{\n{body}}}\n")
    head = ('/* Сгенерировано scripts/skins_css.py из блока <skins> public/cv/cv-skins.js (набор дизайна) — руками не править.\n'
            ' * Переменные shadcn/Tailwind для 12 тем оформления (как в Vice Me); окна и фон — src/styles/globals.css.\n'
            ' * Контраст (WCAG, ≥ 4.5):\n' + ''.join(f' *   {r}\n' for r in report) + ' */\n')
    return head + '\n'.join(out), bad


def main():
    css, bad = build()
    if bad:
        sys.exit('контраст ниже 4.5:1 — ' + '; '.join(bad))
    if '--check' in sys.argv:
        same = os.path.exists(OUT) and open(OUT, encoding='utf-8').read() == css
        print('skins.css совпадает с набором' if same else 'skins.css устарел: python3 scripts/skins_css.py')
        sys.exit(0 if same else 1)
    open(OUT, 'w', encoding='utf-8').write(css)
    print('записан', os.path.relpath(OUT, ROOT))


if __name__ == '__main__':
    main()
