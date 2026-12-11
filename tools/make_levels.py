#!/usr/bin/env python3
"""Генератор картинок для уровней.

Каждая картинка описана фигурами в координатах 0..1 (x вправо, y вниз),
поэтому её можно отрисовать в любом размере сетки.
Запуск:  python3 tools/make_levels.py [папка_для_превью]
Пишет scripts/levels.gd (и превью PNG, если указана папка).
"""
from collections import Counter
import math
import os
import random
import sys

# Цвета должны совпадать с Level.COLORS в scripts/level.gd
PALETTE = {
    "R": "ff3046", "W": "fff9f0", "Y": "ffdf00", "G": "74ef24", "B": "079fff",
    "P": "a52bff", "O": "ff850a", "K": "ae6338", "N": "242137", "D": "00a96d",
    "S": "ff3bab", "A": "aebbd2", "L": "ffd1a0",
    "T": "28e3d3", "V": "494bcf", "M": "913555", "H": "739439",
    "U": "f28170", "C": "bc91ee", "J": "ffbd48", "E": "56828f",
}


# ---------- фигуры ----------

def circle(cx, cy, r):
    return lambda x, y: (x - cx) ** 2 + (y - cy) ** 2 <= r * r

def ellipse(cx, cy, rx, ry):
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1

def rect(x0, y0, x1, y1):
    return lambda x, y: x0 <= x <= x1 and y0 <= y <= y1

def poly(*pts):
    def inside(x, y):
        res = False
        j = len(pts) - 1
        for i in range(len(pts)):
            xi, yi = pts[i]
            xj, yj = pts[j]
            if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                res = not res
            j = i
        return res
    return inside

def both(a, b):
    return lambda x, y: a(x, y) and b(x, y)

def minus(a, b):
    return lambda x, y: a(x, y) and not b(x, y)

def anyof(*shapes):
    return lambda x, y: any(s(x, y) for s in shapes)

def stripes(shape, k, offset=0.0):
    """Каждая вторая диагональная полоска внутри фигуры (k — частота полосок)."""
    return lambda x, y: shape(x, y) and int((x + y) * k + offset) % 2 == 0

def everywhere(x, y):
    return True

def line(x0, y0, x1, y1, w):
    def inside(x, y):
        dx, dy = x1 - x0, y1 - y0
        t = max(0, min(1, ((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy)))
        return math.hypot(x - x0 - t * dx, y - y0 - t * dy) <= w / 2
    return inside


# ---------- картинки ----------
# Список слоёв (цвет, фигура): каждый следующий рисуется поверх.

def kolobok():
    return [
        ("B", everywhere),
        ("G", rect(0, 0.8, 1, 1)),
        ("Y", circle(0.5, 0.55, 0.33)),
        ("N", anyof(circle(0.39, 0.47, 0.05), circle(0.61, 0.47, 0.05))),
        ("R", both(ellipse(0.5, 0.62, 0.15, 0.1), rect(0, 0.62, 1, 1))),
    ]

def muhomor():
    return [
        ("G", everywhere),
        ("W", rect(0.4, 0.45, 0.6, 0.9)),
        ("R", both(ellipse(0.5, 0.5, 0.42, 0.36), rect(0, 0, 1, 0.5))),
        ("W", anyof(circle(0.32, 0.36, 0.05), circle(0.55, 0.26, 0.06),
                    circle(0.7, 0.4, 0.05), circle(0.45, 0.43, 0.04), circle(0.2, 0.46, 0.035))),
    ]

def snegovik():
    return [
        ("B", everywhere),
        ("W", rect(0, 0.9, 1, 1)),
        ("K", anyof(line(0.33, 0.5, 0.12, 0.38, 0.04), line(0.67, 0.5, 0.88, 0.38, 0.04))),
        ("W", anyof(circle(0.5, 0.74, 0.25), circle(0.5, 0.45, 0.18), circle(0.5, 0.22, 0.13))),
        ("R", rect(0.34, 0.31, 0.66, 0.36)),
        ("K", rect(0.37, 0.02, 0.63, 0.12)),
        ("N", anyof(circle(0.44, 0.2, 0.03), circle(0.57, 0.2, 0.03),
                    circle(0.5, 0.42, 0.035), circle(0.5, 0.53, 0.035), circle(0.5, 0.7, 0.035))),
        ("O", poly((0.5, 0.24), (0.5, 0.3), (0.72, 0.27))),
    ]

def yolka():
    return [
        ("B", everywhere),
        ("W", rect(0, 0.85, 1, 1)),
        ("K", rect(0.44, 0.75, 0.56, 0.92)),
        ("G", anyof(poly((0.5, 0.1), (0.25, 0.4), (0.75, 0.4)),
                    poly((0.5, 0.25), (0.18, 0.6), (0.82, 0.6)),
                    poly((0.5, 0.42), (0.1, 0.8), (0.9, 0.8)))),
        ("R", anyof(circle(0.42, 0.35, 0.035), circle(0.6, 0.52, 0.035),
                    circle(0.35, 0.68, 0.035), circle(0.66, 0.72, 0.035), circle(0.5, 0.62, 0.035))),
        ("Y", circle(0.5, 0.09, 0.06)),
    ]

def matreshka():
    return [
        ("Y", everywhere),
        ("R", anyof(ellipse(0.5, 0.66, 0.3, 0.3), circle(0.5, 0.3, 0.2))),
        ("W", circle(0.5, 0.31, 0.11)),
        ("N", anyof(circle(0.44, 0.29, 0.035), circle(0.57, 0.29, 0.035))),
        ("S", anyof(circle(0.42, 0.36, 0.03), circle(0.59, 0.36, 0.03))),
        ("W", ellipse(0.5, 0.73, 0.15, 0.16)),
        ("G", anyof(circle(0.5, 0.7, 0.05), rect(0.48, 0.74, 0.53, 0.85))),
    ]

def bereza():
    return [
        ("B", everywhere),
        ("G", rect(0, 0.82, 1, 1)),
        ("W", rect(0.43, 0.3, 0.57, 0.9)),
        ("N", anyof(rect(0.43, 0.42, 0.5, 0.45), rect(0.5, 0.55, 0.57, 0.58),
                    rect(0.43, 0.68, 0.52, 0.71), rect(0.48, 0.8, 0.57, 0.83))),
        ("D", anyof(ellipse(0.5, 0.25, 0.3, 0.2), ellipse(0.32, 0.38, 0.14, 0.1), ellipse(0.68, 0.38, 0.14, 0.1))),
    ]

def izbushka():
    return [
        ("B", everywhere),
        ("G", rect(0, 0.82, 1, 1)),
        ("K", rect(0.18, 0.45, 0.82, 0.85)),
        ("R", poly((0.5, 0.12), (0.08, 0.48), (0.92, 0.48))),
        ("Y", rect(0.38, 0.55, 0.62, 0.72)),
        ("K", anyof(rect(0.48, 0.55, 0.52, 0.72), rect(0.38, 0.62, 0.62, 0.65))),
    ]

def samovar():
    return [
        ("P", everywhere),
        ("N", rect(0.45, 0.06, 0.55, 0.2)),
        ("Y", anyof(ellipse(0.5, 0.48, 0.28, 0.26), rect(0.38, 0.18, 0.62, 0.3))),
        ("O", anyof(ellipse(0.17, 0.42, 0.08, 0.1), ellipse(0.83, 0.42, 0.08, 0.1))),
        ("P", anyof(ellipse(0.17, 0.42, 0.04, 0.05), ellipse(0.83, 0.42, 0.04, 0.05))),
        ("O", rect(0.22, 0.47, 0.78, 0.52)),
        ("Y", poly((0.38, 0.7), (0.62, 0.7), (0.7, 0.85), (0.3, 0.85))),
        ("O", rect(0.25, 0.85, 0.75, 0.92)),
    ]

def borovik():
    return [
        ("B", everywhere),
        ("G", rect(0, 0.78, 1, 1)),
        ("D", anyof(poly((0.1, 0.9), (0.15, 0.65), (0.2, 0.9)), poly((0.8, 0.92), (0.86, 0.6), (0.92, 0.92)))),
        ("W", anyof(ellipse(0.5, 0.68, 0.14, 0.22))),
        ("K", both(ellipse(0.5, 0.45, 0.36, 0.3), rect(0, 0, 1, 0.48))),
        ("L", both(ellipse(0.5, 0.45, 0.36, 0.3), rect(0, 0.42, 1, 0.48))),
    ]

def ryabina():
    berries = [(-0.14, 0), (0, 0), (0.14, 0), (-0.21, 0.13), (-0.07, 0.13), (0.07, 0.13), (0.21, 0.13),
               (-0.14, 0.26), (0, 0.26), (0.14, 0.26), (-0.07, 0.39), (0.07, 0.39)]
    return [
        ("B", everywhere),
        ("K", anyof(line(0.0, 0.2, 1.0, 0.1, 0.06), line(0.5, 0.15, 0.5, 0.42, 0.04))),
        ("D", anyof(ellipse(0.2, 0.3, 0.14, 0.06), ellipse(0.82, 0.25, 0.14, 0.06), ellipse(0.75, 0.05, 0.12, 0.05))),
        ("R", anyof(*[circle(0.5 + dx, 0.48 + dy, 0.065) for dx, dy in berries])),
        ("W", rect(0, 0.92, 1, 1)),
    ]

def snegir():
    return [
        ("B", everywhere),
        ("K", line(0.0, 0.78, 1.0, 0.7, 0.06)),
        ("W", line(0.0, 0.74, 1.0, 0.66, 0.035)),
        ("A", ellipse(0.5, 0.52, 0.25, 0.2)),
        ("N", poly((0.68, 0.5), (0.95, 0.4), (0.95, 0.5), (0.7, 0.58))),
        ("R", both(ellipse(0.45, 0.56, 0.2, 0.16), rect(0, 0.45, 0.6, 1))),
        ("N", circle(0.3, 0.33, 0.13)),
        ("W", circle(0.26, 0.31, 0.03)),
        ("N", poly((0.15, 0.32), (0.08, 0.36), (0.16, 0.38))),
    ]

def ushanka():
    return [
        ("B", everywhere),
        ("S", ellipse(0.5, 0.62, 0.2, 0.24)),
        ("N", anyof(circle(0.42, 0.6, 0.03), circle(0.58, 0.6, 0.03))),
        ("R", ellipse(0.5, 0.74, 0.06, 0.025)),
        ("K", both(ellipse(0.5, 0.4, 0.36, 0.32), rect(0, 0, 1, 0.4))),
        ("A", anyof(rect(0.12, 0.33, 0.88, 0.45),
                    both(ellipse(0.2, 0.62, 0.09, 0.26), rect(0, 0.4, 1, 1)),
                    both(ellipse(0.8, 0.62, 0.09, 0.26), rect(0, 0.4, 1, 1)))),
        ("K", anyof(line(0.2, 0.86, 0.3, 0.97, 0.035), line(0.8, 0.86, 0.7, 0.97, 0.035))),
    ]

def lisa():
    return [
        ("D", everywhere),
        ("O", anyof(poly((0.1, 0.1), (0.35, 0.3), (0.2, 0.45)), poly((0.9, 0.1), (0.65, 0.3), (0.8, 0.45)),
                    poly((0.15, 0.3), (0.85, 0.3), (0.5, 0.9)), ellipse(0.5, 0.42, 0.33, 0.18))),
        ("N", anyof(poly((0.1, 0.1), (0.2, 0.18), (0.14, 0.24)), poly((0.9, 0.1), (0.8, 0.18), (0.86, 0.24)))),
        ("W", anyof(poly((0.2, 0.5), (0.5, 0.55), (0.5, 0.9)), poly((0.8, 0.5), (0.5, 0.55), (0.5, 0.9)))),
        ("N", anyof(circle(0.36, 0.43, 0.035), circle(0.64, 0.43, 0.035), circle(0.5, 0.86, 0.045))),
    ]

def petushok():
    return [
        ("B", everywhere),
        ("G", rect(0, 0.84, 1, 1)),
        ("K", rect(0.47, 0.7, 0.53, 0.9)),
        ("R", anyof(ellipse(0.48, 0.5, 0.25, 0.2), circle(0.68, 0.3, 0.12),
                    poly((0.3, 0.45), (0.1, 0.2), (0.2, 0.5)), poly((0.3, 0.5), (0.05, 0.4), (0.2, 0.62)))),
        ("Y", anyof(circle(0.66, 0.16, 0.05), circle(0.74, 0.17, 0.045), poly((0.79, 0.29), (0.92, 0.33), (0.79, 0.36)))),
        ("O", ellipse(0.73, 0.43, 0.04, 0.06)),
        ("N", circle(0.71, 0.28, 0.025)),
        ("Y", anyof(line(0.38, 0.68, 0.36, 0.75, 0.03), line(0.55, 0.68, 0.57, 0.75, 0.03))),
    ]

def raketa():
    stars = [(0.1, 0.1), (0.85, 0.15), (0.15, 0.6), (0.9, 0.55), (0.75, 0.85), (0.25, 0.9)]
    return [
        ("N", everywhere),
        ("Y", anyof(*[circle(x, y, 0.025) for x, y in stars])),
        ("S", circle(0.84, 0.24, 0.1)),
        ("P", ellipse(0.5, 1.02, 0.85, 0.3)),
        ("O", poly((0.4, 0.78), (0.6, 0.78), (0.5, 0.98))),
        ("R", anyof(poly((0.38, 0.55), (0.25, 0.8), (0.38, 0.75)), poly((0.62, 0.55), (0.75, 0.8), (0.62, 0.75)))),
        ("W", anyof(ellipse(0.5, 0.45, 0.13, 0.35))),
        ("R", both(ellipse(0.5, 0.45, 0.13, 0.35), rect(0, 0, 1, 0.22))),
        ("B", circle(0.5, 0.42, 0.06)),
        ("R", rect(0.38, 0.72, 0.62, 0.78)),
    ]

def bashnya():
    return [
        ("B", everywhere),
        ("R", anyof(rect(0.26, 0.55, 0.74, 1), rect(0.34, 0.3, 0.66, 0.55))),
        ("W", anyof(*[rect(0.26 + i * 0.13, 0.5, 0.32 + i * 0.13, 0.55) for i in range(4)])),
        ("G", poly((0.5, 0.06), (0.34, 0.31), (0.66, 0.31))),
        ("Y", rect(0.47, 0.0, 0.53, 0.07)),
        ("W", circle(0.5, 0.41, 0.09)),
        ("N", anyof(rect(0.49, 0.35, 0.51, 0.42), rect(0.5, 0.41, 0.56, 0.43))),
        ("N", both(ellipse(0.5, 1, 0.12, 0.2), rect(0, 0.82, 1, 1))),
    ]

def dome(cx, cy, r):
    """Луковичный купол: круг снизу и острый носик сверху."""
    return anyof(circle(cx, cy, r), poly((cx - r * 0.75, cy - r * 0.5), (cx + r * 0.75, cy - r * 0.5), (cx, cy - r * 2.1)))

def star(cx, cy, r, inner=0.45, n=5):
    pts = []
    for i in range(n * 2):
        a = -math.pi / 2 + i * math.pi / n
        k = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(a) * k, cy + math.sin(a) * k))
    return poly(*pts)

def ring(cx, cy, r, w):
    return minus(circle(cx, cy, r), circle(cx, cy, r - w))

def cross(cx, top, h):
    return anyof(rect(cx - 0.008, top, cx + 0.008, top + h), rect(cx - 0.025, top + h * 0.25, cx + 0.025, top + h * 0.4))

def fir(cx, bottom, w, h):
    return anyof(poly((cx, bottom - h), (cx - w * 0.35, bottom - h * 0.5), (cx + w * 0.35, bottom - h * 0.5)),
                 poly((cx, bottom - h * 0.75), (cx - w / 2, bottom - h * 0.1), (cx + w / 2, bottom - h * 0.1)))

def sobor():
    left, mid, right = dome(0.25, 0.38, 0.085), dome(0.5, 0.26, 0.12), dome(0.75, 0.38, 0.085)
    far_l, far_r = dome(0.08, 0.5, 0.06), dome(0.92, 0.5, 0.06)
    return [
        ("B", everywhere),
        ("Y", circle(0.9, 0.08, 0.07)),
        ("W", anyof(ellipse(0.13, 0.1, 0.11, 0.04), ellipse(0.2, 0.07, 0.06, 0.04),
                    ellipse(0.72, 0.13, 0.09, 0.03), ellipse(0.78, 0.11, 0.05, 0.03))),
        ("G", rect(0, 0.9, 1, 1)),
        ("D", anyof(fir(0.05, 0.94, 0.12, 0.2), fir(0.95, 0.94, 0.12, 0.2))),
        # боковые башенки
        ("S", anyof(rect(0.04, 0.55, 0.12, 0.9), rect(0.88, 0.55, 0.96, 0.9))),
        ("N", anyof(rect(0.065, 0.62, 0.095, 0.7), rect(0.905, 0.62, 0.935, 0.7))),
        ("D", far_l), ("W", stripes(far_l, 16)),
        ("D", far_r), ("W", stripes(far_r, 16, 1)),
        # барабаны под куполами
        ("Y", anyof(rect(0.2, 0.45, 0.3, 0.6), rect(0.43, 0.36, 0.57, 0.56), rect(0.7, 0.45, 0.8, 0.6))),
        ("N", anyof(rect(0.235, 0.49, 0.265, 0.56), rect(0.465, 0.42, 0.49, 0.5), rect(0.51, 0.42, 0.535, 0.5),
                    rect(0.735, 0.49, 0.765, 0.56))),
        # главный корпус
        ("R", anyof(rect(0.14, 0.6, 0.86, 0.92), rect(0.38, 0.54, 0.62, 0.6))),
        ("W", anyof(rect(0.14, 0.6, 0.86, 0.625), rect(0.14, 0.75, 0.86, 0.77))),
        ("W", anyof(*[both(rect(0.18 + i * 0.12, 0.66, 0.24 + i * 0.12, 0.73), anyof(rect(0, 0.68, 1, 1), circle(0.21 + i * 0.12, 0.68, 0.03)))
                      for i in range(6) if i not in (2, 3)])),
        ("B", anyof(*[rect(0.195 + i * 0.12, 0.685, 0.225 + i * 0.12, 0.725) for i in range(6) if i not in (2, 3)])),
        ("K", both(ellipse(0.5, 0.92, 0.09, 0.2), rect(0, 0.76, 1, 0.92))),
        ("O", both(ellipse(0.5, 0.92, 0.05, 0.13), rect(0, 0.82, 1, 0.92))),
        ("A", rect(0.1, 0.92, 0.9, 0.96)),
        ("A", rect(0.3, 0.96, 0.7, 1)),
        ("G", left), ("Y", stripes(left, 14)),
        ("P", mid), ("W", stripes(mid, 12)),
        ("O", right), ("R", stripes(right, 14, 1)),
        ("Y", anyof(cross(0.25, 0.13, 0.08), cross(0.5, 0.0, 0.03), cross(0.75, 0.13, 0.08),
                    cross(0.08, 0.32, 0.06), cross(0.92, 0.32, 0.06))),
    ]

def hohloma():
    """Хохломская роспись: золото и алые ягоды на чёрном."""
    berries = [(0.3, 0.3), (0.38, 0.24), (0.36, 0.35), (0.68, 0.62), (0.75, 0.56), (0.74, 0.68),
               (0.25, 0.72), (0.2, 0.78), (0.3, 0.8), (0.72, 0.22), (0.8, 0.28)]
    swirl = anyof(ring(0.5, 0.5, 0.3, 0.05), line(0.5, 0.2, 0.62, 0.05, 0.04), line(0.5, 0.8, 0.38, 0.95, 0.04))
    leaves = anyof(ellipse(0.5, 0.5, 0.12, 0.06), ellipse(0.5, 0.5, 0.06, 0.12),
                   ellipse(0.15, 0.45, 0.07, 0.035), ellipse(0.85, 0.45, 0.07, 0.035),
                   ellipse(0.5, 0.1, 0.035, 0.07), ellipse(0.12, 0.15, 0.06, 0.03), ellipse(0.88, 0.88, 0.06, 0.03),
                   ellipse(0.58, 0.88, 0.05, 0.03), ellipse(0.45, 0.68, 0.05, 0.03), ellipse(0.55, 0.32, 0.05, 0.03))
    return [
        ("N", everywhere),
        ("O", anyof(rect(0, 0, 1, 0.04), rect(0, 0.96, 1, 1), rect(0, 0, 0.04, 1), rect(0.96, 0, 1, 1))),
        ("Y", swirl),
        ("D", leaves),
        ("Y", anyof(ellipse(0.5, 0.5, 0.06, 0.03), ellipse(0.5, 0.5, 0.03, 0.06))),
        ("R", anyof(*[circle(x, y, 0.045) for x, y in berries])),
        ("O", anyof(*[circle(x - 0.01, y - 0.01, 0.015) for x, y in berries])),
        ("R", circle(0.5, 0.5, 0.025)),
    ]

def gzhel():
    """Гжельский чайник: синий узор на белом."""
    body = anyof(ellipse(0.48, 0.6, 0.3, 0.24), rect(0.3, 0.38, 0.66, 0.5))
    return [
        ("B", everywhere),
        ("A", rect(0, 0.5, 1, 1)),
        ("W", anyof(*[circle(0.08 + i * 0.12, 0.04, 0.025) for i in range(8)])),
        ("K", rect(0, 0.76, 1, 1)),
        ("N", rect(0, 0.9, 1, 1)),
        ("W", anyof(body, line(0.74, 0.62, 0.92, 0.36, 0.06), ring(0.17, 0.55, 0.13, 0.05))),
        ("W", anyof(ellipse(0.48, 0.36, 0.2, 0.06), circle(0.48, 0.26, 0.05))),
        ("N", ring(0.48, 0.6, 0.18, 0.03)),
        ("B", anyof(ellipse(0.48, 0.5, 0.04, 0.08), ellipse(0.48, 0.7, 0.04, 0.08),
                    ellipse(0.38, 0.6, 0.08, 0.04), ellipse(0.58, 0.6, 0.08, 0.04))),
        ("N", circle(0.48, 0.6, 0.035)),
        ("B", anyof(rect(0.22, 0.79, 0.74, 0.83), rect(0.3, 0.4, 0.66, 0.43), circle(0.48, 0.26, 0.025))),
        ("N", rect(0.26, 0.84, 0.7, 0.9)),
        ("B", anyof(*[circle(0.22 + i * 0.065, 0.81, 0.012) for i in range(9)])),
    ]

def yozhik():
    spikes = [poly((0.2 + i * 0.07, 0.62), (0.26 + i * 0.07, 0.62), (0.16 + i * 0.07, 0.2 + abs(i - 4) * 0.035))
              for i in range(9)]
    return [
        ("D", everywhere),
        ("G", rect(0, 0.78, 1, 1)),
        ("Y", anyof(*[circle(x, y, 0.025) for x, y in [(0.1, 0.9), (0.85, 0.92), (0.6, 0.95)]])),
        ("K", anyof(both(ellipse(0.48, 0.6, 0.32, 0.25), rect(0, 0, 1, 0.75)), *spikes)),
        ("N", anyof(*[line(0.25 + i * 0.07, 0.6, 0.22 + i * 0.07, 0.42 + abs(i - 3) * 0.03, 0.02) for i in range(7)])),
        ("L", anyof(ellipse(0.75, 0.64, 0.14, 0.12), poly((0.8, 0.58), (0.95, 0.66), (0.82, 0.72)))),
        ("N", anyof(circle(0.94, 0.66, 0.03), circle(0.76, 0.6, 0.025))),
        ("K", anyof(rect(0.3, 0.74, 0.36, 0.8), rect(0.6, 0.74, 0.66, 0.8))),
        ("R", circle(0.45, 0.2, 0.09)),
        ("D", ellipse(0.5, 0.09, 0.05, 0.025)),
        ("W", circle(0.41, 0.17, 0.025)),
        ("K", rect(0.445, 0.08, 0.46, 0.12)),
    ]

def filin():
    return [
        ("N", everywhere),
        ("Y", anyof(star(0.1, 0.1, 0.035), star(0.3, 0.06, 0.025), star(0.6, 0.08, 0.03), star(0.08, 0.5, 0.03))),
        ("W", circle(0.82, 0.18, 0.12)),
        ("N", circle(0.88, 0.14, 0.1)),
        ("K", anyof(line(0.0, 0.84, 1.0, 0.8, 0.07), line(0.7, 0.81, 0.95, 0.95, 0.04))),
        ("D", anyof(ellipse(0.15, 0.78, 0.08, 0.035), ellipse(0.86, 0.9, 0.07, 0.03))),
        ("K", anyof(ellipse(0.5, 0.55, 0.24, 0.27), poly((0.3, 0.3), (0.32, 0.14), (0.42, 0.28)),
                    poly((0.7, 0.3), (0.68, 0.14), (0.58, 0.28)))),
        ("L", ellipse(0.5, 0.65, 0.15, 0.15)),
        ("K", anyof(*[poly((0.42 + dx, 0.58 + dy), (0.46 + dx, 0.58 + dy), (0.44 + dx, 0.62 + dy))
                      for dx in (0, 0.08, 0.16) for dy in (0, 0.08)])),
        ("W", anyof(circle(0.41, 0.4, 0.085), circle(0.59, 0.4, 0.085))),
        ("Y", anyof(circle(0.41, 0.4, 0.055), circle(0.59, 0.4, 0.055))),
        ("N", anyof(circle(0.41, 0.4, 0.025), circle(0.59, 0.4, 0.025))),
        ("O", poly((0.47, 0.46), (0.53, 0.46), (0.5, 0.54))),
        ("O", anyof(*[rect(x, 0.78, x + 0.03, 0.83) for x in (0.4, 0.45, 0.53, 0.58)])),
    ]

def mayak():
    tower = poly((0.42, 0.25), (0.58, 0.25), (0.64, 0.82), (0.36, 0.82))
    return [
        ("P", everywhere),
        ("S", rect(0, 0.45, 1, 0.65)),
        ("O", both(circle(0.85, 0.65, 0.12), rect(0, 0, 1, 0.65))),
        ("Y", anyof(poly((0.5, 0.18), (0.0, 0.05), (0.0, 0.25)), poly((0.5, 0.18), (1.0, 0.08), (1.0, 0.26)))),
        ("B", rect(0, 0.65, 1, 1)),
        ("W", anyof(*[rect(0.05 + i * 0.2 + (r % 2) * 0.1, 0.7 + r * 0.08, 0.13 + i * 0.2 + (r % 2) * 0.1, 0.715 + r * 0.08)
                      for i in range(5) for r in range(4)])),
        ("A", ellipse(0.5, 0.86, 0.3, 0.07)),
        ("W", tower),
        ("R", anyof(both(tower, rect(0, 0.33, 1, 0.43)), both(tower, rect(0, 0.53, 1, 0.63)), both(tower, rect(0, 0.73, 1, 0.82)))),
        ("N", anyof(rect(0.38, 0.22, 0.62, 0.25), rect(0.44, 0.1, 0.56, 0.22))),
        ("Y", rect(0.46, 0.12, 0.54, 0.21)),
        ("R", poly((0.42, 0.1), (0.58, 0.1), (0.5, 0.03))),
        ("K", rect(0.47, 0.73, 0.53, 0.82)),
        ("W", anyof(poly((0.18, 0.72), (0.24, 0.72), (0.2, 0.62)), rect(0.12, 0.72, 0.26, 0.75))),
    ]

def tigr():
    head = anyof(ellipse(0.5, 0.55, 0.36, 0.33), circle(0.22, 0.25, 0.1), circle(0.78, 0.25, 0.1))
    return [
        ("D", everywhere),
        ("G", anyof(*[poly((x, 1), (x + 0.03, 0.82 - (i % 3) * 0.04), (x + 0.06, 1)) for i, x in enumerate([0.0, 0.08, 0.86, 0.93])])),
        ("O", head),
        ("N", anyof(circle(0.22, 0.25, 0.05), circle(0.78, 0.25, 0.05))),
        ("N", anyof(poly((0.42, 0.24), (0.58, 0.24), (0.5, 0.36)), poly((0.47, 0.22), (0.53, 0.22), (0.5, 0.3)),
                    poly((0.15, 0.45), (0.3, 0.48), (0.15, 0.5)), poly((0.85, 0.45), (0.7, 0.48), (0.85, 0.5)),
                    poly((0.15, 0.58), (0.28, 0.58), (0.17, 0.63)), poly((0.85, 0.58), (0.72, 0.58), (0.83, 0.63)),
                    poly((0.3, 0.27), (0.38, 0.32), (0.32, 0.36)), poly((0.7, 0.27), (0.62, 0.32), (0.68, 0.36)))),
        ("W", anyof(ellipse(0.5, 0.72, 0.2, 0.14), ellipse(0.33, 0.45, 0.08, 0.05), ellipse(0.67, 0.45, 0.08, 0.05))),
        ("Y", anyof(circle(0.35, 0.45, 0.04), circle(0.65, 0.45, 0.04))),
        ("N", anyof(rect(0.34, 0.42, 0.36, 0.48), rect(0.64, 0.42, 0.66, 0.48))),
        ("S", poly((0.43, 0.6), (0.57, 0.6), (0.5, 0.67))),
        ("N", anyof(rect(0.49, 0.66, 0.51, 0.74), line(0.5, 0.74, 0.42, 0.78, 0.02), line(0.5, 0.74, 0.58, 0.78, 0.02))),
        ("N", anyof(*[circle(x, y, 0.012) for x in (0.38, 0.62) for y in (0.69, 0.73)])),
    ]

def korabl():
    hull = poly((0.12, 0.62), (0.88, 0.62), (0.78, 0.76), (0.22, 0.76))
    return [
        ("B", everywhere),
        ("Y", circle(0.12, 0.12, 0.07)),
        ("W", anyof(ellipse(0.7, 0.08, 0.1, 0.035), ellipse(0.38, 0.14, 0.08, 0.03))),
        ("K", anyof(rect(0.33, 0.12, 0.36, 0.64), rect(0.6, 0.18, 0.63, 0.64))),
        ("W", anyof(poly((0.37, 0.15), (0.37, 0.56), (0.58, 0.56)), poly((0.32, 0.2), (0.32, 0.56), (0.14, 0.56)),
                    poly((0.64, 0.22), (0.64, 0.56), (0.85, 0.56)))),
        ("R", anyof(rect(0.33, 0.07, 0.42, 0.11), rect(0.6, 0.13, 0.69, 0.17))),
        ("R", anyof(both(poly((0.37, 0.15), (0.37, 0.56), (0.58, 0.56)), rect(0, 0.4, 1, 0.46)),
                    both(poly((0.64, 0.22), (0.64, 0.56), (0.85, 0.56)), rect(0, 0.4, 1, 0.46)))),
        ("K", hull),
        ("O", both(hull, rect(0, 0.62, 1, 0.66))),
        ("Y", anyof(*[circle(0.3 + i * 0.1, 0.7, 0.018) for i in range(5)])),
        ("P", rect(0, 0.76, 1, 1)),
        ("N", anyof(*[both(ellipse(0.06 + i * 0.13 + (r % 2) * 0.06, 0.8 + r * 0.07, 0.07, 0.03), rect(0, 0, 1, 0.8 + r * 0.07))
                      for i in range(8) for r in range(3)])),
        ("W", anyof(*[rect(0.1 + i * 0.25 + (r % 2) * 0.12, 0.83 + r * 0.06, 0.16 + i * 0.25 + (r % 2) * 0.12, 0.845 + r * 0.06)
                      for i in range(4) for r in range(3)])),
    ]

# ---------- фигуры: каждый пятый уровень ----------
# Только сам предмет, без фона: пустые клетки поля так и остаются пустыми.

def yabloko():
    body = anyof(circle(0.37, 0.57, 0.3), circle(0.63, 0.57, 0.3), ellipse(0.5, 0.75, 0.3, 0.17))
    return [
        ("R", minus(body, ellipse(0.5, 0.27, 0.07, 0.06))),
        ("Y", both(body, ellipse(0.74, 0.66, 0.2, 0.28))),
        ("S", ellipse(0.3, 0.45, 0.06, 0.1)),
        ("K", rect(0.44, 0.08, 0.56, 0.32)),
        ("G", poly((0.53, 0.2), (0.7, 0.1), (0.85, 0.14), (0.7, 0.26))),
    ]


def grusha():
    body = anyof(circle(0.5, 0.68, 0.27), ellipse(0.5, 0.42, 0.16, 0.24))
    return [
        ("G", body),
        ("Y", both(body, circle(0.36, 0.6, 0.2))),
        ("O", both(body, circle(0.66, 0.8, 0.12))),
        ("W", ellipse(0.38, 0.62, 0.05, 0.09)),
        ("K", rect(0.44, 0.04, 0.56, 0.22)),
        ("D", poly((0.53, 0.14), (0.68, 0.04), (0.82, 0.08), (0.67, 0.2))),
    ]


def klubnika():
    body = anyof(circle(0.36, 0.42, 0.2), circle(0.64, 0.42, 0.2), poly((0.17, 0.46), (0.83, 0.46), (0.5, 0.94)))
    seeds = [rect(x - 0.03, y - 0.03, x + 0.03, y + 0.03)
             for x, y in ((0.3, 0.38), (0.5, 0.36), (0.7, 0.38), (0.4, 0.5), (0.6, 0.5), (0.3, 0.58),
                          (0.5, 0.62), (0.7, 0.58), (0.42, 0.72), (0.58, 0.72), (0.5, 0.83))]
    # Недозрелая: кончик белый, над ним розовая полоса — чтобы красный не занимал всю ягоду.
    return [
        ("R", body),
        ("S", both(body, rect(0, 0.5, 1, 0.64))),
        ("W", both(body, rect(0, 0.64, 1, 1))),
        ("Y", anyof(*seeds)),
        ("D", anyof(poly((0.25, 0.26), (0.5, 0.18), (0.75, 0.26), (0.62, 0.32), (0.5, 0.27), (0.38, 0.32)),
                    poly((0.4, 0.24), (0.5, 0.06), (0.6, 0.24)))),
        ("G", rect(0.47, 0.04, 0.53, 0.16)),
    ]


def arbuz():
    def half(r):
        return both(circle(0.5, 0.26, r), rect(0, 0.26, 1, 1))
    seeds = [ellipse(x, y, 0.025, 0.04) for x, y in ((0.3, 0.35), (0.42, 0.45), (0.58, 0.45), (0.7, 0.35),
                                                    (0.5, 0.58), (0.36, 0.56), (0.64, 0.56), (0.5, 0.33))]
    return [
        ("D", half(0.48)),
        ("G", half(0.42)),
        ("W", half(0.38)),
        ("R", half(0.35)),
        ("N", anyof(*seeds)),
    ]


def vinograd():
    rows = [(0.22, [0.3, 0.44, 0.58, 0.72]), (0.36, [0.37, 0.51, 0.65]), (0.5, [0.3, 0.44, 0.58, 0.72]),
            (0.64, [0.37, 0.51, 0.65]), (0.78, [0.44, 0.58]), (0.9, [0.51])]
    berries = [circle(x, y + 0.04, 0.075) for y, xs in rows for x in xs]
    # Ягоды трёх сортов вперемешку, чтобы один цвет не занимал всю гроздь.
    return [
        ("P", anyof(*berries[0::3])),
        ("B", anyof(*berries[1::3])),
        ("R", anyof(*berries[2::3])),
        ("S", anyof(*[circle(x - 0.025, y + 0.015, 0.02) for y, xs in rows for x in xs])),
        ("K", line(0.51, 0.02, 0.51, 0.2, 0.05)),
        ("G", poly((0.53, 0.1), (0.72, 0.02), (0.92, 0.08), (0.8, 0.2), (0.62, 0.18))),
    ]


def ananas():
    body = ellipse(0.5, 0.66, 0.24, 0.3)
    return [
        ("O", body),
        # Верх ещё не дозрел — светлее, низ спелый — оранжевый.
        ("L", both(body, rect(0, 0, 1, 0.6))),
        ("Y", both(body, lambda x, y: int((x + y) * 14) % 2 == 0 and int((x - y) * 14) % 2 == 0)),
        ("K", both(body, lambda x, y: abs(((x + y) * 14) % 1 - 0.5) < 0.08 or abs(((x - y) * 14) % 1 - 0.5) < 0.08)),
        ("D", anyof(poly((0.5, 0.02), (0.56, 0.38), (0.44, 0.38)),
                    poly((0.3, 0.1), (0.5, 0.38), (0.4, 0.38)),
                    poly((0.7, 0.1), (0.6, 0.38), (0.5, 0.38)))),
        ("G", anyof(poly((0.18, 0.2), (0.45, 0.38), (0.35, 0.4)), poly((0.82, 0.2), (0.55, 0.4), (0.65, 0.38)))),
    ]


# ---------- уровни 31–40 ----------

def podsolnuh():
    petals = anyof(*[ellipse(0.5 + 0.2 * math.cos(a), 0.36 + 0.2 * math.sin(a), 0.09, 0.09)
                     for a in (i * math.pi / 6 for i in range(12))])
    return [
        ("B", everywhere),
        ("G", anyof(rect(0.47, 0.5, 0.53, 1), ellipse(0.36, 0.74, 0.13, 0.06), ellipse(0.64, 0.66, 0.13, 0.06))),
        ("Y", petals),
        ("K", circle(0.5, 0.36, 0.15)),
        ("N", both(circle(0.5, 0.36, 0.13), lambda x, y: int(x * 30) % 2 == 0 and int(y * 30) % 2 == 0)),
    ]

def bozhya_korovka():
    body = circle(0.5, 0.56, 0.3)
    return [
        ("G", everywhere),
        ("D", ellipse(0.5, 0.56, 0.46, 0.4)),
        ("R", body),
        ("N", anyof(circle(0.5, 0.25, 0.14), both(body, rect(0.485, 0.25, 0.515, 0.9)),
                    circle(0.36, 0.48, 0.06), circle(0.64, 0.48, 0.06), circle(0.33, 0.67, 0.055),
                    circle(0.67, 0.67, 0.055), circle(0.43, 0.78, 0.045), circle(0.57, 0.78, 0.045),
                    line(0.44, 0.16, 0.36, 0.05, 0.025), line(0.56, 0.16, 0.64, 0.05, 0.025))),
        ("W", anyof(circle(0.45, 0.22, 0.03), circle(0.55, 0.22, 0.03))),
    ]

def morkovka():
    body = poly((0.32, 0.3), (0.68, 0.3), (0.52, 0.98), (0.48, 0.98))
    return [
        ("O", body),
        ("S", both(body, stripes(everywhere, 11))),
        ("Y", both(body, ellipse(0.50, 0.43, 0.10, 0.12))),
        ("L", both(body, ellipse(0.51, 0.65, 0.08, 0.10))),
        ("R", both(body, anyof(circle(0.57, 0.38, 0.052), circle(0.42, 0.53, 0.061), circle(0.54, 0.70, 0.049)))),
        ("K", anyof(line(0.38, 0.45, 0.48, 0.45, 0.02), line(0.52, 0.6, 0.6, 0.6, 0.02), line(0.42, 0.75, 0.5, 0.75, 0.02))),
        ("G", anyof(ellipse(0.4, 0.17, 0.07, 0.14), ellipse(0.6, 0.17, 0.07, 0.14), ellipse(0.5, 0.12, 0.07, 0.16))),
        ("D", anyof(rect(0.48, 0.12, 0.52, 0.3), rect(0.39, 0.14, 0.41, 0.28), rect(0.59, 0.14, 0.61, 0.28))),
    ]

def vishnya():
    return [
        ("K", anyof(line(0.3, 0.68, 0.55, 0.12, 0.035), line(0.7, 0.62, 0.55, 0.12, 0.035))),
        ("G", poly((0.55, 0.12), (0.72, 0.02), (0.92, 0.1), (0.74, 0.22))),
        ("R", anyof(circle(0.3, 0.72, 0.2), circle(0.7, 0.66, 0.2))),
        ("S", anyof(circle(0.24, 0.65, 0.05), circle(0.64, 0.59, 0.05))),
    ]

def kit():
    body = anyof(ellipse(0.45, 0.58, 0.32, 0.2), poly((0.7, 0.6), (0.92, 0.42), (0.96, 0.6), (0.88, 0.7)))
    return [
        ("B", everywhere),
        ("W", anyof(*[ellipse(0.1 + i * 0.2, 0.95, 0.12, 0.05) for i in range(5)])),
        ("P", body),
        ("S", both(body, ellipse(0.42, 0.72, 0.26, 0.09))),
        ("N", anyof(circle(0.27, 0.53, 0.03), line(0.18, 0.64, 0.32, 0.66, 0.02))),
        ("W", anyof(line(0.42, 0.37, 0.42, 0.2, 0.04), line(0.42, 0.22, 0.3, 0.12, 0.035), line(0.42, 0.22, 0.54, 0.12, 0.035))),
    ]

def panda():
    return [
        ("G", everywhere),
        ("D", anyof(rect(0.04, 0, 0.12, 1), rect(0.86, 0, 0.94, 1), rect(0.0, 0.3, 0.16, 0.32), rect(0.84, 0.6, 0.98, 0.62))),
        ("N", anyof(circle(0.26, 0.26, 0.11), circle(0.74, 0.26, 0.11))),
        ("W", ellipse(0.5, 0.56, 0.34, 0.31)),
        ("N", anyof(ellipse(0.37, 0.52, 0.08, 0.1), ellipse(0.63, 0.52, 0.08, 0.1), ellipse(0.5, 0.68, 0.06, 0.04))),
        ("W", anyof(circle(0.38, 0.5, 0.03), circle(0.62, 0.5, 0.03))),
        ("S", anyof(circle(0.27, 0.66, 0.04), circle(0.73, 0.66, 0.04))),
    ]

def balalaika():
    body = poly((0.5, 0.42), (0.2, 0.92), (0.8, 0.92))
    return [
        ("Y", everywhere),
        ("R", body),
        ("O", both(body, anyof(rect(0, 0.84, 1, 1), circle(0.36, 0.8, 0.04), circle(0.64, 0.8, 0.04)))),
        ("K", anyof(rect(0.45, 0.04, 0.55, 0.5), rect(0.41, 0.0, 0.59, 0.1))),
        ("N", circle(0.5, 0.66, 0.06)),
        ("W", line(0.5, 0.08, 0.5, 0.86, 0.02)),
    ]

def babochka():
    wings = anyof(ellipse(0.3, 0.36, 0.22, 0.2), ellipse(0.7, 0.36, 0.22, 0.2),
                  ellipse(0.34, 0.68, 0.15, 0.15), ellipse(0.66, 0.68, 0.15, 0.15))
    return [
        ("B", everywhere),
        ("P", wings),
        ("S", both(wings, anyof(ellipse(0.3, 0.36, 0.15, 0.13), ellipse(0.7, 0.36, 0.15, 0.13),
                                ellipse(0.34, 0.68, 0.09, 0.09), ellipse(0.66, 0.68, 0.09, 0.09)))),
        ("Y", anyof(circle(0.27, 0.33, 0.05), circle(0.73, 0.33, 0.05), circle(0.34, 0.68, 0.035), circle(0.66, 0.68, 0.035))),
        ("N", anyof(ellipse(0.5, 0.52, 0.04, 0.3), line(0.49, 0.25, 0.38, 0.08, 0.02), line(0.51, 0.25, 0.62, 0.08, 0.02))),
    ]

def kot():
    head = anyof(ellipse(0.5, 0.6, 0.34, 0.28), poly((0.18, 0.5), (0.2, 0.12), (0.42, 0.36)), poly((0.82, 0.5), (0.8, 0.12), (0.58, 0.36)))
    return [
        ("P", everywhere),
        ("O", head),
        ("S", anyof(poly((0.23, 0.42), (0.24, 0.2), (0.36, 0.36)), poly((0.77, 0.42), (0.76, 0.2), (0.64, 0.36)))),
        ("W", ellipse(0.5, 0.72, 0.16, 0.12)),
        ("G", anyof(ellipse(0.37, 0.54, 0.07, 0.06), ellipse(0.63, 0.54, 0.07, 0.06))),
        ("N", anyof(ellipse(0.37, 0.54, 0.025, 0.055), ellipse(0.63, 0.54, 0.025, 0.055))),
        ("S", poly((0.46, 0.65), (0.54, 0.65), (0.5, 0.7))),
        ("W", anyof(line(0.08, 0.66, 0.32, 0.7, 0.015), line(0.08, 0.76, 0.32, 0.74, 0.015),
                    line(0.92, 0.66, 0.68, 0.7, 0.015), line(0.92, 0.76, 0.68, 0.74, 0.015))),
    ]

def limon():
    body = anyof(ellipse(0.5, 0.56, 0.36, 0.26), poly((0.1, 0.56), (0.18, 0.46), (0.18, 0.66)), poly((0.9, 0.56), (0.82, 0.46), (0.82, 0.66)))
    return [
        ("Y", body),
        ("W", ellipse(0.38, 0.47, 0.06, 0.03)),
        ("D", poly((0.52, 0.3), (0.66, 0.1), (0.86, 0.12), (0.7, 0.28))),
        ("K", line(0.5, 0.31, 0.56, 0.24, 0.03)),
    ]


# ---------- аркада, путешествия и принты ----------


def donut_print():
    pastry = circle(0.5, 0.52, 0.38)
    icing = circle(0.5, 0.48, 0.33)
    hole = circle(0.50, 0.51, 0.10)
    return [
        ("P", everywhere), ("B", stripes(everywhere, 4)),
        ("O", pastry), ("S", icing), ("K", hole),
        ("Y", anyof(line(0.26, 0.40, 0.33, 0.36, 0.07), line(0.58, 0.26, 0.65, 0.31, 0.07), line(0.69, 0.58, 0.75, 0.53, 0.07))),
        ("W", anyof(line(0.37, 0.25, 0.43, 0.23, 0.06), line(0.27, 0.61, 0.34, 0.64, 0.07), line(0.54, 0.69, 0.62, 0.68, 0.06))),
        ("B", anyof(line(0.58, 0.39, 0.65, 0.42, 0.06), line(0.39, 0.72, 0.44, 0.75, 0.06), line(0.70, 0.44, 0.74, 0.40, 0.07))),
    ]


def arcade():
    cabinet = poly((0.24, 0.12), (0.75, 0.12), (0.75, 0.53), (0.82, 0.64), (0.82, 0.91), (0.18, 0.91), (0.18, 0.64), (0.24, 0.53))
    return [
        ("D", everywhere), ("G", stripes(everywhere, 5)), ("P", cabinet),
        ("N", rect(0.30, 0.26, 0.70, 0.55)), ("B", rect(0.34, 0.30, 0.66, 0.51)),
        ("Y", anyof(rect(0.27, 0.16, 0.73, 0.22), star(0.5, 0.41, 0.12))),
        ("S", rect(0.19, 0.62, 0.81, 0.73)), ("R", circle(0.65, 0.65, 0.07)),
        ("W", anyof(circle(0.37, 0.63, 0.065), rect(0.42, 0.80, 0.58, 0.87))),
    ]


def cactus_desert():
    arms = anyof(rect(0.43, 0.27, 0.60, 0.75), rect(0.24, 0.41, 0.43, 0.57), rect(0.24, 0.29, 0.33, 0.55),
                 rect(0.59, 0.36, 0.77, 0.49), rect(0.69, 0.22, 0.77, 0.46), circle(0.515, 0.26, 0.085))
    return [
        ("S", everywhere), ("O", rect(0, 0.56, 1, 1)), ("L", ellipse(0.48, 1.06, 0.61, 0.35)),
        ("Y", circle(0.18, 0.18, 0.12)), ("D", arms), ("G", both(arms, stripes(everywhere, 8))),
        ("R", anyof(circle(0.72, 0.21, 0.075), circle(0.52, 0.22, 0.05))),
        ("K", poly((0.34, 0.72), (0.67, 0.72), (0.61, 0.94), (0.40, 0.94))),
        ("Y", rect(0.33, 0.71, 0.68, 0.77)),
    ]


def sushi_plate():
    pattern = lambda x, y: (int(x * 8) + int(y * 8)) % 2 == 0
    roll = anyof(ellipse(0.32, 0.42, 0.22, 0.19), ellipse(0.67, 0.60, 0.22, 0.19))
    return [
        ("R", everywhere), ("S", pattern), ("B", ellipse(0.50, 0.55, 0.46, 0.38)),
        ("A", ellipse(0.50, 0.58, 0.39, 0.31)), ("N", roll),
        ("W", anyof(ellipse(0.32, 0.39, 0.17, 0.14), ellipse(0.67, 0.57, 0.17, 0.14))),
        ("O", anyof(circle(0.32, 0.39, 0.085), circle(0.66, 0.56, 0.08))),
        ("G", anyof(circle(0.38, 0.44, 0.047), circle(0.73, 0.61, 0.046))),
        ("Y", anyof(line(0.15, 0.12, 0.63, 0.28, 0.054), line(0.24, 0.07, 0.70, 0.23, 0.054))),
    ]


def robot():
    head = rect(0.18, 0.26, 0.82, 0.75)
    return [
        ("P", everywhere), ("B", stripes(everywhere, 4)),
        ("A", anyof(rect(0.09, 0.43, 0.91, 0.61), line(0.52, 0.28, 0.52, 0.13, 0.08))),
        ("Y", circle(0.52, 0.13, 0.09)), ("W", head), ("S", rect(0.18, 0.66, 0.82, 0.75)),
        ("N", rect(0.26, 0.36, 0.74, 0.57)),
        ("G", anyof(rect(0.32, 0.41, 0.43, 0.51), rect(0.57, 0.41, 0.68, 0.51))),
        ("O", anyof(circle(0.29, 0.68, 0.06), circle(0.71, 0.68, 0.06), rect(0.42, 0.79, 0.58, 0.92))),
    ]


def coral_reef():
    fish = ellipse(0.58, 0.47, 0.24, 0.17)
    coral = anyof(line(0.19, 0.94, 0.19, 0.65, 0.09), line(0.19, 0.78, 0.09, 0.66, 0.07), line(0.19, 0.83, 0.30, 0.67, 0.065),
                  line(0.74, 0.99, 0.75, 0.73, 0.10), line(0.75, 0.84, 0.88, 0.70, 0.075), line(0.75, 0.90, 0.64, 0.80, 0.075))
    return [
        ("P", everywhere), ("B", lambda x, y: y < 0.57 + 0.08 * math.sin(x * 8)),
        ("D", ellipse(0.50, 1.20, 0.79, 0.37)), ("S", coral),
        ("Y", anyof(fish, poly((0.26, 0.30), (0.41, 0.46), (0.25, 0.58)))),
        ("O", both(fish, stripes(everywhere, 8))), ("N", circle(0.70, 0.43, 0.052)),
        ("W", anyof(circle(0.75, 0.23, 0.052), circle(0.84, 0.14, 0.037), circle(0.60, 0.16, 0.041))),
        ("G", anyof(ellipse(0.45, 0.90, 0.28, 0.073), ellipse(0.92, 0.91, 0.16, 0.084))),
    ]


def capybara():
    body = anyof(ellipse(0.45, 0.63, 0.30, 0.18), ellipse(0.65, 0.47, 0.23, 0.18))
    return [
        ("G", everywhere), ("D", stripes(everywhere, 4)), ("B", ellipse(0.52, 0.91, 0.54, 0.15)),
        ("K", anyof(ellipse(0.32, 0.78, 0.065, 0.11), ellipse(0.54, 0.77, 0.065, 0.11), circle(0.54, 0.31, 0.076))),
        ("L", body), ("K", both(body, rect(0.13, 0.62, 0.88, 0.82))),
        ("O", ellipse(0.73, 0.52, 0.15, 0.12)), ("N", anyof(circle(0.68, 0.41, 0.045), ellipse(0.84, 0.51, 0.052, 0.043))),
        ("Y", circle(0.61, 0.22, 0.11)), ("R", circle(0.63, 0.20, 0.065)),
    ]


def cassette():
    case = rect(0.10, 0.27, 0.90, 0.78)
    wheels = anyof(circle(0.30, 0.51, 0.10), circle(0.70, 0.51, 0.10))
    return [
        ("P", everywhere), ("S", rect(0, 0.66, 1, 1)), ("B", case),
        ("Y", rect(0.14, 0.31, 0.86, 0.42)), ("W", rect(0.20, 0.43, 0.80, 0.62)),
        ("N", wheels), ("P", rect(0.41, 0.47, 0.59, 0.54)),
        ("S", poly((0.33, 0.64), (0.67, 0.64), (0.73, 0.78), (0.27, 0.78))),
        ("Y", star(0.13, 0.14, 0.12)),
    ]


def neon_city():
    buildings = anyof(rect(0.06, 0.48, 0.24, 0.96), rect(0.28, 0.30, 0.47, 0.96), rect(0.53, 0.42, 0.71, 0.96), rect(0.75, 0.20, 0.94, 0.96))
    windows = lambda x, y: int(x * 18) % 3 != 0 and int(y * 16) % 3 == 0
    return [
        ("P", everywhere), ("S", rect(0, 0.41, 1, 0.71)), ("O", circle(0.48, 0.36, 0.23)),
        ("N", buildings), ("B", both(buildings, windows)),
        ("Y", both(buildings, both(windows, lambda x, y: 0.26 < x < 0.48 or x > 0.72))),
        ("D", rect(0, 0.85, 1, 1)), ("G", stripes(rect(0, 0.91, 1, 0.96), 10)),
    ]


def astronaut():
    helmet = circle(0.50, 0.47, 0.32)
    return [
        ("N", everywhere), ("P", stripes(everywhere, 5)),
        ("Y", anyof(star(0.13, 0.20, 0.10), star(0.87, 0.31, 0.09), star(0.84, 0.79, 0.12))),
        ("A", anyof(rect(0.32, 0.61, 0.68, 0.91), circle(0.18, 0.51, 0.09), circle(0.82, 0.51, 0.09))),
        ("W", helmet), ("B", ellipse(0.50, 0.47, 0.25, 0.19)),
        ("D", ellipse(0.55, 0.52, 0.16, 0.10)),
        ("S", anyof(circle(0.40, 0.39, 0.065), rect(0.40, 0.79, 0.60, 0.86))),
        ("O", rect(0.31, 0.68, 0.69, 0.74)),
    ]


def checker_stickers():
    checks = lambda x, y: (int(x * 6) + int(y * 6)) % 2 == 0
    return [
        ("W", everywhere), ("P", checks),
        ("Y", circle(0.30, 0.34, 0.20)), ("N", anyof(circle(0.23, 0.28, 0.045), circle(0.37, 0.28, 0.045), ellipse(0.30, 0.39, 0.085, 0.047))),
        ("S", star(0.72, 0.29, 0.23)), ("R", star(0.72, 0.29, 0.13)),
        ("B", anyof(circle(0.57, 0.70, 0.15), circle(0.77, 0.70, 0.12))),
        ("G", anyof(circle(0.22, 0.76, 0.12), circle(0.87, 0.87, 0.09))),
    ]


def flying_saucer():
    beam = poly((0.41, 0.56), (0.59, 0.56), (0.80, 1), (0.20, 1))
    return [
        ("P", everywhere), ("N", rect(0, 0, 1, 0.32)), ("B", beam),
        ("G", both(beam, rect(0.41, 0.63, 0.59, 1))),
        ("W", ellipse(0.50, 0.40, 0.23, 0.18)), ("G", ellipse(0.50, 0.39, 0.14, 0.12)),
        ("S", ellipse(0.50, 0.56, 0.39, 0.15)), ("O", ellipse(0.50, 0.52, 0.35, 0.09)),
        ("Y", anyof(circle(0.23, 0.57, 0.055), circle(0.50, 0.62, 0.06), circle(0.77, 0.57, 0.055))),
    ]


def jellyfish():
    arms = anyof(*[line(x, 0.48, x + sway, 0.85, 0.09) for x, sway in ((0.33, -0.08), (0.44, 0.07), (0.56, -0.03), (0.66, 0.12))])
    cap = both(ellipse(0.50, 0.44, 0.34, 0.27), rect(0, 0, 1, 0.52))
    return [
        ("D", everywhere), ("B", lambda x, y: y < 0.73 + 0.10 * math.sin(x * 14)),
        ("P", arms), ("S", cap), ("R", both(cap, rect(0, 0.45, 1, 0.55))),
        ("W", anyof(ellipse(0.37, 0.32, 0.11, 0.05), circle(0.80, 0.22, 0.065), circle(0.13, 0.60, 0.05))),
        ("N", anyof(circle(0.40, 0.43, 0.05), circle(0.61, 0.43, 0.05))),
        ("Y", anyof(star(0.16, 0.81, 0.11), star(0.85, 0.78, 0.10))),
    ]


def surf_wave():
    wave = lambda x, y: y > 0.60 + 0.13 * math.sin(x * 8)
    board = poly((0.16, 0.72), (0.32, 0.43), (0.63, 0.26), (0.77, 0.28), (0.69, 0.41), (0.38, 0.72))
    return [
        ("S", everywhere), ("O", circle(0.20, 0.24, 0.14)),
        ("B", wave), ("D", lambda x, y: y > 0.79 + 0.09 * math.sin(x * 8)),
        ("W", both(wave, lambda x, y: y < 0.65 + 0.13 * math.sin(x * 8))),
        ("Y", board), ("R", both(board, stripes(everywhere, 4))),
    ]


def dinosaur():
    animal = anyof(ellipse(0.48, 0.61, 0.26, 0.19), ellipse(0.70, 0.38, 0.19, 0.14), rect(0.61, 0.42, 0.75, 0.63),
                   poly((0.10, 0.45), (0.41, 0.59), (0.30, 0.67)), rect(0.39, 0.66, 0.48, 0.87), rect(0.59, 0.65, 0.71, 0.84))
    return [
        ("O", everywhere), ("L", rect(0, 0.62, 1, 1)), ("R", circle(0.18, 0.24, 0.14)),
        ("D", ellipse(0.48, 0.99, 0.52, 0.13)), ("G", animal),
        ("Y", both(animal, ellipse(0.54, 0.63, 0.19, 0.11))),
        ("B", anyof(poly((0.24, 0.55), (0.29, 0.42), (0.36, 0.55)), poly((0.36, 0.51), (0.43, 0.37), (0.52, 0.52)))),
        ("N", anyof(circle(0.74, 0.34, 0.052), line(0.74, 0.43, 0.87, 0.43, 0.055))),
    ]


def disco():
    ball = circle(0.50, 0.52, 0.35)
    mirrors = lambda x, y: (int(x * 11) + int(y * 11)) % 2 == 0
    return [
        ("P", everywhere), ("N", stripes(everywhere, 6)),
        ("Y", anyof(star(0.14, 0.19, 0.11), star(0.87, 0.27, 0.12), star(0.18, 0.83, 0.10))),
        ("W", line(0.50, 0, 0.50, 0.24, 0.055)), ("B", ball), ("S", both(ball, mirrors)),
        ("A", both(ellipse(0.41, 0.40, 0.20, 0.15), ball)),
        ("W", anyof(star(0.36, 0.36, 0.14), star(0.68, 0.63, 0.11))),
        ("G", circle(0.88, 0.76, 0.09)),
    ]


def dragon():
    head = poly((0.28, 0.29), (0.44, 0.22), (0.73, 0.28), (0.71, 0.46), (0.87, 0.57), (0.78, 0.73), (0.43, 0.72), (0.23, 0.58))
    return [
        ("D", everywhere), ("B", stripes(everywhere, 4)), ("G", head),
        ("Y", anyof(poly((0.35, 0.38), (0.26, 0.10), (0.48, 0.30)), poly((0.55, 0.32), (0.65, 0.12), (0.69, 0.34)))),
        ("S", poly((0.24, 0.48), (0.10, 0.34), (0.15, 0.61), (0.29, 0.67))),
        ("L", ellipse(0.67, 0.61, 0.20, 0.10)), ("N", anyof(circle(0.53, 0.46, 0.07), circle(0.75, 0.58, 0.04))),
        ("R", star(0.22, 0.82, 0.13)), ("O", star(0.90, 0.29, 0.11)),
    ]


# ---------- вторая серия рисунков ----------


def penguin():
    body = ellipse(0.52, 0.55, 0.30, 0.38)
    return [
        ("B", everywhere), ("P", stripes(rect(0, 0, 1, 0.66), 4)),
        ("A", rect(0, 0.75, 1, 1)), ("W", ellipse(0.53, 0.91, 0.46, 0.15)),
        ("O", anyof(ellipse(0.39, 0.89, 0.12, 0.067), ellipse(0.65, 0.89, 0.12, 0.067))),
        ("N", body), ("W", ellipse(0.53, 0.62, 0.22, 0.26)),
        ("G", rect(0.27, 0.44, 0.80, 0.55)), ("Y", poly((0.43, 0.36), (0.65, 0.36), (0.54, 0.48))),
        ("W", anyof(circle(0.40, 0.32, 0.057), circle(0.67, 0.32, 0.057))),
    ]


def fox_camp():
    head = poly((0.17, 0.26), (0.37, 0.42), (0.63, 0.42), (0.84, 0.24), (0.81, 0.63), (0.50, 0.86), (0.19, 0.64))
    return [
        ("D", everywhere), ("G", stripes(everywhere, 4)), ("P", rect(0, 0.75, 1, 1)),
        ("Y", circle(0.16, 0.15, 0.11)), ("O", head),
        ("R", both(head, rect(0, 0, 1, 0.44))),
        ("W", both(head, anyof(ellipse(0.33, 0.69, 0.22, 0.13), ellipse(0.67, 0.69, 0.22, 0.13)))),
        ("N", anyof(circle(0.37, 0.56, 0.05), circle(0.63, 0.56, 0.05), circle(0.51, 0.75, 0.065))),
    ]


def comic_lightning():
    bolt = poly((0.61, 0.09), (0.23, 0.57), (0.47, 0.57), (0.38, 0.91), (0.80, 0.42), (0.55, 0.42))
    return [
        ("B", everywhere), ("P", stripes(everywhere, 4)),
        ("R", star(0.51, 0.51, 0.49, inner=0.76, n=9)),
        ("S", star(0.51, 0.51, 0.40, inner=0.76, n=9)),
        ("Y", bolt), ("W", both(bolt, lambda x, y: x + y < 0.95)),
        ("O", anyof(star(0.15, 0.18, 0.12), star(0.85, 0.82, 0.12))),
    ]


def octopus():
    tentacles = anyof(*[line(x, 0.54, x + sway, 0.87, 0.11) for x, sway in ((0.29, -0.16), (0.4, -0.06), (0.58, 0.07), (0.72, 0.16))])
    return [
        ("P", everywhere), ("B", lambda x, y: y < 0.65 + 0.07 * math.sin(x * 13)),
        ("D", ellipse(0.50, 1.06, 0.70, 0.22)), ("R", tentacles),
        ("S", ellipse(0.52, 0.46, 0.33, 0.27)),
        ("W", anyof(circle(0.38, 0.42, 0.085), circle(0.63, 0.43, 0.085))),
        ("N", anyof(circle(0.39, 0.44, 0.048), circle(0.63, 0.45, 0.048))),
        ("Y", anyof(star(0.16, 0.20, 0.10), star(0.86, 0.26, 0.12), circle(0.52, 0.62, 0.055))),
    ]


def sneaker():
    shoe = poly((0.13, 0.54), (0.30, 0.53), (0.43, 0.30), (0.68, 0.35), (0.72, 0.54), (0.90, 0.66), (0.87, 0.79), (0.12, 0.79))
    return [
        ("D", everywhere), ("G", stripes(everywhere, 4)), ("N", rect(0, 0.78, 1, 1)),
        ("P", shoe), ("W", both(shoe, rect(0, 0.70, 1, 0.80))), ("S", both(shoe, stripes(everywhere, 5))),
        ("Y", anyof(line(0.43, 0.44, 0.57, 0.47, 0.055), line(0.37, 0.52, 0.53, 0.57, 0.055), star(0.79, 0.19, 0.12))),
    ]


def monster_badges():
    return [
        ("B", everywhere), ("A", lambda x, y: x + y < 0.79),
        ("S", rect(0, 0.76, 1, 1)), ("G", circle(0.33, 0.34, 0.23)),
        ("P", circle(0.64, 0.64, 0.24)),
        ("W", anyof(circle(0.34, 0.32, 0.12), circle(0.64, 0.61, 0.12))),
        ("N", anyof(circle(0.35, 0.34, 0.065), circle(0.65, 0.63, 0.065))),
        ("Y", anyof(star(0.79, 0.19, 0.12), star(0.18, 0.77, 0.12))),
    ]


def ramen():
    bowl = ellipse(0.50, 0.65, 0.39, 0.29)
    top = ellipse(0.50, 0.54, 0.39, 0.17)
    return [
        ("P", everywhere), ("B", stripes(everywhere, 5)), ("S", rect(0, 0.71, 1, 1)),
        ("R", bowl), ("O", top), ("Y", both(top, stripes(everywhere, 9))),
        ("W", circle(0.42, 0.52, 0.11)), ("D", rect(0.63, 0.39, 0.72, 0.55)),
        ("K", anyof(line(0.49, 0.47, 0.78, 0.13, 0.06), line(0.62, 0.50, 0.89, 0.21, 0.06))),
    ]


def bubble_tea():
    cup = poly((0.24, 0.31), (0.76, 0.31), (0.65, 0.92), (0.36, 0.92))
    return [
        ("P", everywhere), ("B", stripes(everywhere, 4)), ("S", line(0.51, 0.38, 0.65, 0.07, 0.10)),
        ("L", cup), ("O", both(cup, rect(0, 0.57, 1, 1))),
        ("K", anyof(circle(0.43, 0.71, 0.06), circle(0.56, 0.77, 0.07), circle(0.47, 0.86, 0.062))),
        ("W", ellipse(0.50, 0.32, 0.29, 0.067)), ("Y", star(0.17, 0.18, 0.12)), ("R", star(0.85, 0.61, 0.11)),
    ]


def stained_glass():
    return [
        ("N", everywhere),
        ("B", poly((0, 0.05), (0.49, 0.05), (0.31, 0.43), (0.05, 0.51))),
        ("P", poly((0.52, 0.05), (0.94, 0.11), (0.94, 0.54), (0.58, 0.37))),
        ("S", poly((0.06, 0.56), (0.31, 0.46), (0.44, 0.91), (0.05, 0.93))),
        ("D", poly((0.92, 0.60), (0.66, 0.48), (0.52, 0.95), (0.95, 0.92))),
        ("Y", star(0.50, 0.50, 0.34)), ("W", circle(0.50, 0.50, 0.10)),
        ("O", anyof(circle(0.16, 0.20, 0.07), circle(0.78, 0.73, 0.075))),
    ]


def festival_mask():
    mask = poly((0.10, 0.34), (0.20, 0.20), (0.50, 0.36), (0.80, 0.20), (0.90, 0.34), (0.81, 0.68),
                (0.63, 0.79), (0.50, 0.66), (0.37, 0.79), (0.19, 0.68))
    return [
        ("D", everywhere), ("B", stripes(everywhere, 4)),
        ("P", mask), ("S", both(mask, lambda x, y: x > 0.51)),
        ("Y", anyof(circle(0.21, 0.29, 0.08), circle(0.5, 0.42, 0.08), circle(0.79, 0.29, 0.08))),
        ("N", anyof(ellipse(0.32, 0.52, 0.14, 0.085), ellipse(0.68, 0.52, 0.14, 0.085))),
        ("W", anyof(star(0.15, 0.83, 0.12), star(0.85, 0.84, 0.11))),
    ]


# Уровни-фигуры: без фона и без деталей на нём.
FIGURES = {"Яблоко", "Груша", "Клубника", "Арбуз", "Виноград", "Ананас", "Морковка", "Вишня", "Лимон"}


# (название, функция) по порядку уровней. Размер поля растёт с номером десятка (SIZES).
# Сложность уровня от списка не зависит — см. Level.difficulty_of.
LEVELS = [
    ("Колобок", kolobok), ("Мухомор", muhomor), ("Снеговик", snegovik), ("Ёлка", yolka),
    ("Яблоко", yabloko), ("Донат", donut_print), ("Аркада", arcade), ("Кактус", cactus_desert),
    ("Суши", sushi_plate), ("Груша", grusha),
    ("Робот", robot), ("Коралловый риф", coral_reef), ("Пингвин", penguin), ("Капибара", capybara),
    ("Клубника", klubnika), ("Лиса в кемпинге", fox_camp), ("Кассета", cassette), ("Комикс с молнией", comic_lightning),
    ("Неоновый город", neon_city), ("Арбуз", arbuz),
    ("Космонавт", astronaut), ("Принт со стикерами", checker_stickers), ("НЛО", flying_saucer), ("Осьминог", octopus), ("Виноград", vinograd),
    ("Медуза", jellyfish), ("Сёрфинг", surf_wave), ("Кроссовок", sneaker), ("Динозавр", dinosaur), ("Ананас", ananas),
    ("Диско", disco), ("Значки-монстрики", monster_badges), ("Морковка", morkovka), ("Вишня", vishnya),
    ("Рамэн", ramen), ("Бабл-ти", bubble_tea), ("Дракон", dragon), ("Витраж", stained_glass), ("Карнавальная маска", festival_mask), ("Лимон", limon),
]

# Цветовые циклы меняют рисунок, сохраняя маску, соседство цветов и порядок их перебора.
# Это важно для обучающих раскладок и сохраняет силуэты фигур.
ART_PALETTES = {
    "Колобок": ("BP", "SR"),
    "Мухомор": ("GD", "RS"),
    "Снеговик": ("BA", "RS"),
    "Ёлка": ("BP", "YO"),
    "Яблоко": ("SL", "GD"),
    "Груша": ("OL", "WA"),
    "Клубника": ("WL",),
    "Арбуз": ("RS",),
    "Виноград": ("BA", "RS"),
    "Ананас": ("LW",),
    "Морковка": ("SL",),
    "Вишня": ("SL",),
    "Лимон": ("OL",),
}

# Размер сетки по десяткам уровней.
SIZES = [18, 20, 24, 24, 24, 24, 24, 24, 24, 24]
# Фигуры не занимают всё поле, поэтому сетка у них крупнее — чтобы блоков было примерно как у соседей.
FIGURE_SIZES = [24, 26, 30, 30, 30, 30, 30, 30, 30, 30]


def fit(layers):
    """Растягивает фигуру, чтобы она почти касалась краёв поля (с сохранением пропорций)."""
    steps = 200
    points = [((c + 0.5) / steps, (r + 0.5) / steps) for r in range(steps) for c in range(steps)]
    inside = [(x, y) for x, y in points if any(shape(x, y) for _, shape in layers)]
    x0, x1 = min(x for x, _ in inside), max(x for x, _ in inside)
    y0, y1 = min(y for _, y in inside), max(y for _, y in inside)
    side = max(x1 - x0, y1 - y0) * 1.04
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2

    def remap(shape):
        return lambda x, y: shape(cx + (x - 0.5) * side, cy + (y - 0.5) * side)
    return [(color, remap(shape)) for color, shape in layers]


# Тень (нижний и правый край фигуры) и блик (верхний и левый) для каждого цвета.
# Свет падает слева сверху. None — тени или блика у цвета нет.
SHADE = {"R": "K", "W": "A", "Y": "O", "G": "D", "B": "P", "P": "N", "O": "K",
         "K": "N", "N": None, "D": "N", "S": "R", "A": "N", "L": "O"}
# Блик — только более светлый вариант того же оттенка, иначе картинка рябит.
LIGHT = {"R": "S", "W": None, "Y": "W", "G": None, "B": None, "P": None, "O": "Y",
         "K": "L", "N": None, "D": "G", "S": "W", "A": "W", "L": "W"}


def background_details(color, name):
    """Немного деталей на однотонном фоне: облака и солнце на небе, звёзды ночью.
    Фон должен быть спокойным, чтобы картинка на нём читалась."""
    rng = random.Random(name)
    if color == "B":
        clouds = []
        for cx, cy in ((0.2, 0.12), (0.62, 0.16), (0.14, 0.45)):
            cx, cy = cx + rng.uniform(-0.05, 0.05), cy + rng.uniform(-0.04, 0.04)
            clouds += [ellipse(cx, cy, 0.14, 0.06), circle(cx - 0.05, cy - 0.04, 0.06), circle(cx + 0.04, cy - 0.05, 0.065)]
        return [("Y", circle(0.9, 0.08, 0.1)), ("W", anyof(*clouds))]
    if color == "N":
        stars = [star(x, y, 0.045) for x, y in ((rng.random(), rng.random()) for _ in range(10))]
        return [("Y", anyof(*stars))]
    return []


def render(layers, n, name=""):
    figure = name in FIGURES
    if not figure:
        layers = layers[:1] + background_details(layers[0][0], name) + layers[1:]
    grid = [["."] * n for _ in range(n)]
    owner = [[-1] * n for _ in range(n)]  # какой слой нарисовал клетку
    for r in range(n):
        for c in range(n):
            x, y = (c + 0.5) / n, (r + 0.5) / n
            for i, (col, shape) in enumerate(layers):
                if shape(x, y):
                    grid[r][c] = col
                    owner[r][c] = i
    add_volume(grid, owner, 0 if figure else 1)
    merge_rare(grid)
    return ["".join(row) for row in grid]


def add_volume(grid, owner, first_layer):
    """Тени и блики по краям фигур. Тонкие детали (глаза, полоски) не трогаем."""
    n = len(grid)
    out = [row[:] for row in grid]

    def same(r, c, k):
        return 0 <= r < n and 0 <= c < n and owner[r][c] == k

    for r in range(n):
        for c in range(n):
            k = owner[r][c]
            if k < first_layer:
                continue  # фон и пустые клетки
            color = grid[r][c]
            # Край снизу или справа, а фигура в эту сторону толщиной хотя бы 3 клетки.
            if (not same(r + 1, c, k) and same(r - 1, c, k) and same(r - 2, c, k)) or \
               (not same(r, c + 1, k) and same(r, c - 1, k) and same(r, c - 2, k)):
                if SHADE[color]:
                    out[r][c] = SHADE[color]
            elif not same(r - 1, c, k) and same(r + 1, c, k) and same(r + 2, c, k) and \
                    same(r, c - 1, k) and same(r, c + 1, k) and same(r + 1, c - 1, k):
                # Блик только на верхнем крае, и только посреди ровного участка.
                if LIGHT[color]:
                    out[r][c] = LIGHT[color]
    for r in range(n):
        grid[r][:] = out[r]


# Меньше стольких блоков одного цвета на поле не бывает: у стрелка должно быть хотя бы MIN_AMMO
# патронов (Level.MIN_AMMO в scripts/level.gd), а патронов каждого цвета ровно столько, сколько блоков.
MIN_BLOCKS = 10


def merge_rare(grid):
    """Редкие цвета (мелкие детали) перекрашивает в самый частый цвет соседних клеток."""
    n = len(grid)
    while True:
        counts = {}
        for row in grid:
            for ch in row:
                if ch != ".":
                    counts[ch] = counts.get(ch, 0) + 1
        rare = [ch for ch in counts if counts[ch] < MIN_BLOCKS]
        if not rare:
            return
        color = min(rare, key=lambda ch: counts[ch])
        cells = [(r, c) for r in range(n) for c in range(n) if grid[r][c] == color]
        others = [ch for ch in counts if ch != color]
        fallback = max(others, key=lambda ch: counts[ch])
        new = {}
        for r, c in cells:
            near = {}
            for dr in (-1, 0, 1):
                for dc in (-1, 0, 1):
                    rr, cc = r + dr, c + dc
                    if 0 <= rr < n and 0 <= cc < n and grid[rr][cc] not in (".", color):
                        # Соседи по стороне важнее соседей по диагонали.
                        near[grid[rr][cc]] = near.get(grid[rr][cc], 0) + (2 if dr == 0 or dc == 0 else 1)
            new[(r, c)] = max(near, key=near.get) if near else fallback
        for (r, c), ch in new.items():
            grid[r][c] = ch


# Уровни 41–80: отдельные пиксельные рисунки. Геометрия задаёт тему,
# а близкие оттенки дробят большие цветовые области на небольшие участки.
def garden_tree(blossom=False):
    canopy = anyof(circle(0.31, 0.41, 0.21), circle(0.68, 0.42, 0.22),
                   circle(0.50, 0.29, 0.26))
    leaves = "S" if blossom else "D"
    light = "U" if blossom else "G"
    return [
        ("B", rect(0.10, 0.12, 0.90, 0.77)),
        ("H", ellipse(0.50, 0.88, 0.48, 0.13)),
        ("K", anyof(rect(0.43, 0.36, 0.56, 0.86),
                    line(0.50, 0.69, 0.27, 0.48, 0.08), line(0.51, 0.62, 0.69, 0.42, 0.07))),
        (leaves, canopy),
        (light, both(canopy, anyof(ellipse(0.30, 0.30, 0.14, 0.17), ellipse(0.58, 0.23, 0.24, 0.14)))),
        ("W" if blossom else "J", anyof(circle(0.31, 0.41, 0.07), circle(0.56, 0.29, 0.069), circle(0.72, 0.45, 0.07))),
    ]


def anime_portrait(hair, costume, style):
    fringe = [
        poly((0.23, 0.32), (0.32, 0.19), (0.75, 0.25), (0.76, 0.48),
             (0.62, 0.36), (0.49, 0.50), (0.48, 0.34), (0.33, 0.45)),
        poly((0.21, 0.38), (0.30, 0.20), (0.70, 0.21), (0.78, 0.38),
             (0.59, 0.54), (0.54, 0.34), (0.42, 0.38), (0.36, 0.51)),
        poly((0.24, 0.34), (0.38, 0.19), (0.74, 0.24), (0.75, 0.42),
             (0.54, 0.30), (0.32, 0.50)),
    ][style]
    face = ellipse(0.50, 0.49, 0.26, 0.26)
    eyes = anyof(ellipse(0.38, 0.52, 0.065, 0.052), ellipse(0.62, 0.52, 0.065, 0.052))
    ornament = [
        star(0.71, 0.27, 0.11), circle(0.30, 0.24, 0.095),
        poly((0.22, 0.32), (0.29, 0.10), (0.44, 0.28)),
    ][style]
    return [
        ("E", circle(0.50, 0.49, 0.47)),
        (hair, ellipse(0.50, 0.47, 0.34, 0.37)),
        (costume, ellipse(0.50, 0.90, 0.37, 0.18)),
        ("L", face), ("U", rect(0.45, 0.68, 0.55, 0.79)),
        ("W", poly((0.31, 0.77), (0.49, 0.89), (0.67, 0.77), (0.50, 0.96))),
        (hair, fringe), ("N", eyes), ("J", ornament),
        ("M", ellipse(0.50, 0.63, 0.06, 0.035)),
    ]


def pocket_creature(body, accent, kind):
    ears = [
        anyof(ellipse(0.27, 0.31, 0.11, 0.20), ellipse(0.71, 0.31, 0.11, 0.20)),
        anyof(poly((0.22, 0.46), (0.20, 0.13), (0.45, 0.35)),
              poly((0.78, 0.46), (0.80, 0.13), (0.55, 0.35))),
        anyof(circle(0.23, 0.36, 0.13), circle(0.77, 0.35, 0.13)),
    ][kind]
    head = ellipse(0.50, 0.55, 0.32, 0.29)
    mark = [
        star(0.50, 0.34, 0.13),
        poly((0.47, 0.25), (0.57, 0.25), (0.51, 0.36), (0.61, 0.36),
             (0.45, 0.54), (0.49, 0.40), (0.41, 0.40)),
        ellipse(0.50, 0.33, 0.17, 0.06),
    ][kind]
    return [
        ("V", circle(0.50, 0.51, 0.47)),
        (body, ears), (body, head),
        (accent, ellipse(0.50, 0.71, 0.22, 0.13)), (accent, mark),
        ("W", anyof(ellipse(0.37, 0.52, 0.09, 0.105), ellipse(0.63, 0.52, 0.09, 0.105))),
        ("N", anyof(ellipse(0.39, 0.54, 0.048, 0.07), ellipse(0.61, 0.54, 0.048, 0.07))),
        ("M", ellipse(0.50, 0.66, 0.065, 0.035)),
    ]


def mountain_temple():
    ridge = poly((0.02, 0.80), (0.45, 0.25), (0.57, 0.25), (0.98, 0.80))
    snow = poly((0.28, 0.47), (0.45, 0.25), (0.57, 0.25), (0.74, 0.47),
                (0.61, 0.42), (0.53, 0.51), (0.44, 0.43), (0.37, 0.51))
    return [
        ("U", rect(0.02, 0.10, 0.98, 0.81)), ("J", circle(0.73, 0.28, 0.15)),
        ("V", ridge), ("W", snow), ("E", rect(0.02, 0.77, 0.98, 0.95)),
        ("M", anyof(rect(0.25, 0.60, 0.31, 0.92), rect(0.69, 0.60, 0.75, 0.92))),
        ("R", anyof(rect(0.18, 0.61, 0.82, 0.67), rect(0.22, 0.71, 0.78, 0.76))),
        ("N", poly((0.13, 0.56), (0.50, 0.62), (0.87, 0.56), (0.79, 0.65), (0.21, 0.65))),
    ]



def basketball():
    ball = circle(0.52, 0.53, 0.36)
    seams = anyof(line(0.16, 0.51, 0.86, 0.53, 0.063), line(0.50, 0.17, 0.51, 0.90, 0.063),
                  ring(0.15, 0.52, 0.26, 0.07), ring(0.88, 0.55, 0.24, 0.07))
    return [
        ("V", rect(0.05, 0.10, 0.95, 0.91)),
        ("A", poly((0.05, 0.65), (0.95, 0.31), (0.95, 0.63), (0.05, 0.89))),
        ("O", ball), ("J", both(ball, ellipse(0.45, 0.38, 0.31, 0.20))),
        ("N", both(ball, seams)),
    ]


def ringed_planet():
    body = circle(0.51, 0.48, 0.26)
    rings = minus(ellipse(0.51, 0.51, 0.47, 0.16), ellipse(0.51, 0.51, 0.34, 0.085))
    return [
        ("N", circle(0.50, 0.50, 0.47)), ("V", rect(0.15, 0.46, 0.85, 0.68)),
        ("J", rings), ("O", body), ("U", both(body, rect(0.20, 0.34, 0.80, 0.54))),
        ("L", both(body, rect(0.20, 0.43, 0.80, 0.48))),
        ("J", both(rings, rect(0, 0.52, 1, 0.78))),
        ("W", anyof(star(0.24, 0.24, 0.10), star(0.76, 0.78, 0.10))),
    ]


def steam_train():
    wheels = anyof(circle(0.24, 0.73, 0.12), circle(0.50, 0.73, 0.12), circle(0.75, 0.73, 0.10))
    return [
        ("E", rect(0.05, 0.11, 0.95, 0.84)),
        ("H", rect(0.05, 0.76, 0.95, 0.91)),
        ("R", anyof(rect(0.10, 0.44, 0.88, 0.70), rect(0.14, 0.32, 0.40, 0.66))),
        ("J", rect(0.10, 0.67, 0.92, 0.74)),
        ("N", wheels), ("K", anyof(circle(0.24, 0.73, 0.057), circle(0.50, 0.73, 0.057), circle(0.75, 0.73, 0.05))),
        ("T", rect(0.20, 0.36, 0.35, 0.49)), ("N", rect(0.69, 0.30, 0.79, 0.48)),
        ("W", anyof(circle(0.76, 0.25, 0.085), circle(0.65, 0.18, 0.085), circle(0.53, 0.13, 0.09))),
    ]


def birthday_cake():
    tiers = anyof(rect(0.18, 0.55, 0.82, 0.82), rect(0.30, 0.38, 0.70, 0.55))
    return [
        ("C", circle(0.50, 0.52, 0.46)), ("T", ellipse(0.50, 0.83, 0.45, 0.09)),
        ("K", tiers), ("S", anyof(rect(0.18, 0.57, 0.82, 0.66), rect(0.30, 0.38, 0.70, 0.47))),
        ("L", rect(0.19, 0.70, 0.81, 0.77)),
        ("W", anyof(rect(0.37, 0.24, 0.44, 0.38), rect(0.47, 0.22, 0.54, 0.38), rect(0.57, 0.24, 0.64, 0.38))),
        ("J", anyof(circle(0.404, 0.21, 0.057), circle(0.50, 0.17, 0.063), circle(0.604, 0.21, 0.057))),
    ]


def volcano():
    slope = poly((0.08, 0.89), (0.37, 0.41), (0.57, 0.41), (0.90, 0.89))
    return [
        ("U", circle(0.50, 0.50, 0.46)),
        ("V", slope), ("M", both(slope, rect(0.10, 0.68, 0.90, 0.90))),
        ("O", poly((0.37, 0.41), (0.58, 0.41), (0.70, 0.73), (0.51, 0.59), (0.41, 0.72))),
        ("J", line(0.46, 0.44, 0.57, 0.63, 0.07)),
        ("A", anyof(circle(0.43, 0.31, 0.12), circle(0.56, 0.23, 0.12), circle(0.68, 0.19, 0.086))),
    ]


def synthesizer():
    keys = rect(0.16, 0.48, 0.84, 0.77)
    return [
        ("V", circle(0.50, 0.49, 0.46)),
        ("N", rect(0.12, 0.31, 0.88, 0.82)), ("W", keys),
        ("E", both(keys, lambda x, y: int((x - 0.16) * 13) % 2 == 0)),
        ("N", both(rect(0.21, 0.47, 0.78, 0.63), lambda x, y: int(x * 13) % 3 != 0)),
        ("T", rect(0.19, 0.36, 0.46, 0.45)), ("S", rect(0.55, 0.37, 0.64, 0.44)),
        ("J", rect(0.70, 0.36, 0.81, 0.44)),
    ]


def origami_crane():
    return [
        ("E", circle(0.50, 0.50, 0.46)), ("T", rect(0.10, 0.70, 0.90, 0.83)),
        ("W", poly((0.12, 0.43), (0.56, 0.55), (0.70, 0.30), (0.65, 0.72), (0.40, 0.72))),
        ("A", poly((0.12, 0.43), (0.52, 0.63), (0.40, 0.72))),
        ("C", poly((0.34, 0.19), (0.69, 0.45), (0.56, 0.64))),
        ("W", poly((0.61, 0.49), (0.72, 0.27), (0.84, 0.34), (0.74, 0.38), (0.65, 0.68))),
        ("J", poly((0.80, 0.33), (0.93, 0.39), (0.76, 0.43))),
    ]



def mountain_sunset():
    ridge = poly((0.05, 0.79), (0.32, 0.39), (0.47, 0.57), (0.70, 0.34), (0.95, 0.79))
    return [
        ("S", rect(0.05, 0.11, 0.95, 0.89)),
        ("J", circle(0.47, 0.42, 0.23)), ("V", ridge),
        ("W", poly((0.58, 0.49), (0.70, 0.34), (0.79, 0.48), (0.71, 0.44), (0.66, 0.51))),
        ("E", rect(0.05, 0.75, 0.95, 0.89)),
    ]



def lantern_fish():
    body = ellipse(0.58, 0.48, 0.27, 0.20)
    tail = poly((0.38, 0.49), (0.13, 0.27), (0.17, 0.48), (0.10, 0.68), (0.39, 0.55))
    return [
        ("D", rect(0.05, 0.08, 0.95, 0.91)),
        ("V", ellipse(0.56, 0.82, 0.31, 0.067)),
        ("R", tail),
        ("J", both(tail, poly((0.09, 0.24), (0.38, 0.45), (0.23, 0.50)))),
        ("O", body),
        ("R", both(body, ellipse(0.62, 0.62, 0.26, 0.14))),
        ("Y", both(body, ellipse(0.50, 0.37, 0.21, 0.09))),
        ("M", poly((0.51, 0.51), (0.45, 0.69), (0.66, 0.57))),
        ("N", circle(0.73, 0.43, 0.071)),
        ("W", circle(0.70, 0.41, 0.027)),
        ("T", anyof(circle(0.82, 0.21, 0.06), circle(0.90, 0.32, 0.055))),
    ]


def faceted_pear():
    body = anyof(ellipse(0.51, 0.64, 0.31, 0.26), ellipse(0.50, 0.46, 0.21, 0.24))
    return [
        ("V", rect(0.06, 0.07, 0.95, 0.93)),
        ("N", ellipse(0.56, 0.84, 0.35, 0.084)),
        ("G", body),
        ("H", both(body, poly((0.60, 0.28), (0.97, 0.42), (0.91, 0.91), (0.49, 0.92), (0.65, 0.66)))),
        ("Y", both(body, ellipse(0.40, 0.47, 0.12, 0.16))),
        ("O", line(0.50, 0.32, 0.57, 0.15, 0.08)),
        ("D", ellipse(0.66, 0.23, 0.15, 0.069)),
    ]


def isometric_cabin():
    return [
        ("B", rect(0.05, 0.08, 0.95, 0.92)),
        ("D", poly((0.11, 0.75), (0.64, 0.63), (0.94, 0.78), (0.59, 0.92))),
        ("O", poly((0.16, 0.49), (0.52, 0.52), (0.52, 0.85), (0.16, 0.76))),
        ("M", poly((0.52, 0.51), (0.84, 0.41), (0.84, 0.74), (0.52, 0.85))),
        ("R", poly((0.09, 0.50), (0.29, 0.24), (0.59, 0.48), (0.52, 0.58))),
        ("P", poly((0.29, 0.24), (0.63, 0.15), (0.91, 0.42), (0.58, 0.53))),
        ("S", line(0.29, 0.25, 0.63, 0.15, 0.048)),
        ("Y", anyof(rect(0.21, 0.57, 0.34, 0.69), rect(0.64, 0.54, 0.76, 0.67))),
        ("N", rect(0.39, 0.66, 0.49, 0.80)),
    ]


def faceted_trophy():
    cup = poly((0.26, 0.22), (0.73, 0.22), (0.67, 0.52), (0.55, 0.64),
               (0.55, 0.75), (0.70, 0.81), (0.70, 0.88), (0.30, 0.88),
               (0.30, 0.81), (0.45, 0.75), (0.45, 0.64), (0.32, 0.52))
    return [
        ("P", rect(0.05, 0.08, 0.95, 0.92)),
        ("N", ellipse(0.55, 0.85, 0.34, 0.078)),
        ("O", anyof(ring(0.25, 0.37, 0.14, 0.08), ring(0.75, 0.37, 0.14, 0.08))),
        ("Y", cup),
        ("O", both(cup, lambda x, y: x > 0.54 + 0.06 * (y - 0.5) or y > 0.80)),
        ("W", both(cup, line(0.33, 0.29, 0.39, 0.50, 0.071))),
        ("R", star(0.50, 0.41, 0.105)),
    ]


def shaded_panda():
    head = ellipse(0.51, 0.53, 0.33, 0.30)
    return [
        ("G", rect(0.05, 0.08, 0.95, 0.92)),
        ("H", anyof(rect(0.09, 0.09, 0.15, 0.92), rect(0.83, 0.10, 0.91, 0.92),
                    ellipse(0.51, 0.82, 0.31, 0.085))),
        ("N", anyof(circle(0.26, 0.31, 0.13), circle(0.75, 0.31, 0.13))),
        ("W", head),
        ("T", both(head, ellipse(0.64, 0.71, 0.27, 0.13))),
        ("N", anyof(ellipse(0.38, 0.51, 0.085, 0.105), ellipse(0.64, 0.51, 0.085, 0.105),
                    ellipse(0.52, 0.65, 0.066, 0.045))),
        ("W", anyof(circle(0.39, 0.52, 0.029), circle(0.62, 0.52, 0.029))),
        ("S", anyof(ellipse(0.29, 0.62, 0.06, 0.032), ellipse(0.73, 0.62, 0.06, 0.032))),
    ]


def shaded_sailboat():
    return [
        ("B", rect(0.05, 0.08, 0.95, 0.92)),
        ("D", rect(0.05, 0.73, 0.95, 0.92)),
        ("V", poly((0.42, 0.71), (0.92, 0.81), (0.72, 0.88), (0.25, 0.83))),
        ("O", poly((0.15, 0.65), (0.79, 0.65), (0.88, 0.59), (0.72, 0.79), (0.28, 0.79))),
        ("R", poly((0.22, 0.73), (0.77, 0.73), (0.72, 0.79), (0.28, 0.79))),
        ("N", line(0.52, 0.20, 0.52, 0.68, 0.053)),
        ("W", poly((0.49, 0.19), (0.49, 0.62), (0.20, 0.62))),
        ("T", poly((0.49, 0.30), (0.49, 0.62), (0.33, 0.62))),
        ("W", poly((0.56, 0.32), (0.76, 0.61), (0.55, 0.61))),
        ("Y", poly((0.53, 0.20), (0.68, 0.23), (0.53, 0.29))),
    ]



def compass_rose():
    return [
        ("N", lambda x, y: False),
        ("D", star(0.50, 0.50, 0.47, inner=0.76, n=8)),
        ("V", ring(0.50, 0.50, 0.33, 0.073)),
        ("T", star(0.50, 0.50, 0.43, inner=0.28, n=4)),
        ("J", star(0.50, 0.50, 0.28, inner=0.52, n=4)),
        ("W", circle(0.50, 0.50, 0.10)),
        ("O", anyof(circle(0.28, 0.28, 0.055), circle(0.72, 0.28, 0.055),
                    circle(0.28, 0.72, 0.055), circle(0.72, 0.72, 0.055))),
    ]


def woven_leaf():
    leaf = poly((0.16, 0.70), (0.28, 0.37), (0.61, 0.21), (0.85, 0.17), (0.82, 0.46),
                (0.68, 0.73), (0.43, 0.85), (0.24, 0.80))
    ribs = anyof(*[line(x, y, x + dx, y + dy, 0.045) for x, y, dx, dy in
        ((0.37, 0.65, -0.07, -0.18), (0.48, 0.56, -0.06, -0.19), (0.62, 0.46, -0.05, -0.16),
         (0.39, 0.64, 0.20, 0.05), (0.52, 0.53, 0.18, 0.06), (0.64, 0.43, 0.12, 0.04))])
    return [
        ("N", lambda x, y: False), ("H", leaf),
        ("G", both(leaf, lambda x, y: x + y < 1.07 and y < 0.64)),
        ("D", both(leaf, lambda x, y: x + y > 1.29)),
        ("T", both(leaf, ribs)),
        ("J", line(0.19, 0.86, 0.73, 0.34, 0.041)),
    ]


THEMED_LEVELS = [
    ("Лунный ушастик", lambda: pocket_creature("C", "T", 0)),
    ("Цветущая сакура", lambda: garden_tree(True)),
    ("Рыжая лиса", lisa), ("Звёздная ученица", lambda: anime_portrait("V", "S", 0)),
    ("Рыба-фонарик", lantern_fish), ("Лесной филин", filin), ("Баскетбол", basketball),
    ("Молниехвост", lambda: pocket_creature("J", "U", 1)),
    ("Деревянная избушка", isometric_cabin), ("Гонка · Горный храм", mountain_temple),
    ("Планета с кольцами", ringed_planet),
    ("Космическая ракета", raketa), ("Портрет ниндзя", lambda: anime_portrait("E", "D", 1)),
    ("Божья коровка", bozhya_korovka), ("Летняя берёза", bereza),
    ("Тигрёнок", tigr), ("Паровоз", steam_train),
    ("Ягодная рябина", ryabina), ("Мозаика · Компас", compass_rose), ("Гонка · Парусник", shaded_sailboat),
    ("Лесной дух", lambda: pocket_creature("H", "Y", 2)),
    ("Праздничный торт", birthday_cake), ("Рыжая заклинательница", lambda: anime_portrait("U", "V", 2)),
    ("Подсолнух", podsolnuh), ("Морской маяк", mayak), ("Панда в бамбуке", shaded_panda),
    ("Мозаика · Лист с прожилками", woven_leaf), ("Золотой кубок", faceted_trophy), ("Петушок", petushok),
    ("Гонка · Извержение", volcano),
    ("Вулканчик", lambda: pocket_creature("M", "O", 1)),
    ("Старый дуб", garden_tree), ("Уличная певица", lambda: anime_portrait("M", "T", 0)),
    ("Спелая груша", faceted_pear), ("Гжельский чайник", gzhel), ("Синтезатор", synthesizer),
    ("Балалайка", balalaika), ("Оригами", origami_crane),
    ("Ледяная рыцарша", lambda: anime_portrait("C", "V", 1)), ("Гонка · Ледяной ушастик", lambda: pocket_creature("A", "B", 0)),
]


def themed_mosaic(index, draw, with_light=False):
    size = 21 + index // 10
    if index < 0 or index % 10 == 9:
        size = 18 + int(index >= 30) - int(index == 9)
    if draw == shaded_sailboat or draw == volcano:
        size = 16
    elif draw in {lantern_fish, shaded_panda, compass_rose, woven_leaf}:
        size = 27
    layers = draw()
    scene = SCENES[index + 1]
    subject = layers[1:]
    landscape = layers[0][1]
    # Портреты в парке и городе получают полноценный кадр за силуэтом.
    if 0 <= index < 40 and index + 41 in {44, 53, 63, 73, 79}:
        landscape = rect(0.04, 0.06, 0.96, 0.94)
    background = scene_layers(scene, index, landscape)
    grid = []
    lighting = []
    for row in range(size):
        line = []
        light_row = []
        for col in range(size):
            x, y = (col + 0.5) / size, (row + 0.5) / size
            color = next((color for color, shape in reversed(subject) if shape(x, y)), None)
            is_background = color is None
            if is_background:
                color = next((color for color, shape in reversed(background) if shape(x, y)), ".") if landscape(x, y) else "."
            shade = x * 0.27 + y * 0.55 + 0.11 * math.sin(x * 5 + y * 2)
            light_row.append(str(min(3, max(0, int(shade * 5)))) if is_background and color != "." else "0")
            line.append(color)
        grid.append(line)
        lighting.append("".join(light_row))
    # Сначала закрепляем смысловые цвета, затем объединяем редкие клетки
    # с ближайшим уже присутствующим цветом без изменения силуэта.
    rows = ["".join(row) for row in grid]
    preferred = dict(zip("AKLUCJE", "WOWOPYD"))
    colors = map_palette(rows, contrast=True, preferred=preferred)
    colored = [list(row.translate(str.maketrans(colors))) for row in rows]
    colored = ["".join(row) for row in colored]
    counts = Counter("".join(colored))
    counts.pop(".", None)
    common = [color for color, count in counts.items() if count >= 8]
    remap = {color: min(common, key=lambda other: distance(PALETTE[color], PALETTE[other]))
             for color in counts if color not in common}
    result = [row.translate(str.maketrans(remap)) for row in colored]
    return (result, lighting) if with_light else result





# Каждый мотив собран из отдельных планов: небо, дальний силуэт и передний план.
SCENES = (
    "mountains",
    "night", "garden", "woods", "park", "sea", "night", "city", "night", "woods", "mountains",
    "night", "night", "city", "garden", "woods", "woods", "city", "garden", "garden", "sea",
    "woods", "table", "park", "garden", "sea", "woods", "woods", "stage", "garden", "mountains",
    "mountains", "woods", "city", "garden", "table", "stage", "stage", "sea", "park", "night",
)


def cloud(x, y, width):
    return anyof(ellipse(x, y, width, width * 0.30),
                 ellipse(x - width * 0.25, y - width * 0.20, width * 0.47, width * 0.35),
                 ellipse(x + width * 0.31, y - width * 0.10, width * 0.43, width * 0.31))


def scene_layers(scene, index, landscape):
    sway = (index % 5 - 2) * 0.035
    clouds = anyof(cloud(0.17, 0.22, 0.15), cloud(0.80, 0.18 + sway, 0.17), cloud(0.61, 0.34, 0.12))
    if scene == "sea":
        return [
            ("B", landscape), ("T", clouds),
            ("D", lambda x, y: y > 0.69 + 0.055 * math.sin(x * 12)),
            ("T", anyof(ellipse(0.16, 0.77, 0.13, 0.026), ellipse(0.81, 0.83, 0.16, 0.030),
                        ellipse(0.40, 0.90, 0.16, 0.027))),
            ("V", lambda x, y: y > 0.86 + 0.046 * math.sin(x * 10 + 1)),
        ]
    if scene == "night":
        return [
            ("V", landscape), ("P", ellipse(0.5, 0.72, 0.62, 0.25)),
            ("N", lambda x, y: y > 0.84 + 0.06 * math.cos(x * 10)),
            ("T", anyof(star(0.18, 0.20, 0.087), star(0.75, 0.16, 0.077),
                        star(0.89, 0.39, 0.075), star(0.12, 0.66, 0.07))),
            ("W", minus(circle(0.77, 0.28, 0.105), circle(0.81, 0.25, 0.087))),
        ]
    if scene == "mountains":
        sky = "P" if index == 29 else "B"
        return [
            (sky, landscape), ("O", ellipse(0.74, 0.23, 0.20, 0.15)), ("W", clouds),
            ("V", poly((0, 0.78), (0.27, 0.33), (0.52, 0.65), (0.75, 0.41), (1, 0.72), (1, 0.93), (0, 0.93))),
            ("S", poly((0.16, 0.51), (0.27, 0.33), (0.42, 0.52), (0.28, 0.46))),
            ("D", lambda x, y: y > 0.82 + 0.05 * math.sin(x * 9)),
        ]
    if scene == "city":
        skyline = anyof(*[rect(x, h, x + width, 0.72)
                         for x, h, width in [(0.04, 0.38, 0.12), (0.18, 0.50, 0.12), (0.69, 0.43, 0.13), (0.84, 0.33, 0.12)]])
        return [
            ("B", landscape), ("W", clouds), ("V", skyline),
            ("Y", both(skyline, lambda x, y: int(x * 22) % 3 == 1 and int(y * 20) % 4 == 2)),
            ("D", rect(0, 0.69, 1, 1)),
            ("N", poly((0.43, 0.62), (0.57, 0.62), (0.80, 1), (0.19, 1))),
            ("W", anyof(line(0.50, 0.74, 0.49, 0.81, 0.028), line(0.49, 0.86, 0.48, 0.95, 0.038))),
        ]
    if scene in {"park", "woods", "garden"}:
        trees = anyof(ellipse(0.11, 0.44, 0.16, 0.22), ellipse(0.90, 0.40, 0.19, 0.24),
                      ellipse(0.22, 0.60, 0.17, 0.13), ellipse(0.82, 0.61, 0.17, 0.14))
        path = poly((0.48, 0.67), (0.56, 0.67), (0.73, 1), (0.30, 1))
        petals = anyof(circle(0.11, 0.78, 0.052), circle(0.81, 0.77, 0.053), circle(0.87, 0.90, 0.059))
        return [
            ("B", landscape), ("W", clouds),
            ("D", trees), ("H", both(trees, lambda x, y: y > 0.46 + 0.07 * math.cos(x * 12))),
            ("G", lambda x, y: y > 0.73 + 0.065 * math.sin(x * 9)),
            ("J", path if scene == "park" else petals),
        ]
    if scene == "table":
        return [
            ("S", landscape), ("P", ellipse(0.50, 0.50, 0.47, 0.31)),
            ("O", rect(0, 0.73, 1, 1)), ("N", ellipse(0.52, 0.81, 0.37, 0.086)),
            ("J", anyof(ellipse(0.15, 0.76, 0.11, 0.024), ellipse(0.84, 0.91, 0.10, 0.028))),
        ]
    return [
        ("P", landscape), ("V", rect(0.0, 0.75, 1.0, 1.0)),
        ("M", poly((0.07, 0.08), (0.25, 0.08), (0.42, 0.75), (0.25, 0.79))),
        ("D", poly((0.72, 0.09), (0.89, 0.09), (0.74, 0.81), (0.57, 0.75))),
        ("N", ellipse(0.51, 0.85, 0.35, 0.098)),
    ]


SOURCE_PALETTE = PALETTE
PALETTE = {'W': 'ffffff', 'N': '404349', 'G': '55f62d', 'D': '2a9a88', 'B': '00a4ff', 'Y': 'ffee3a', 'R': 'da1314', 'S': 'ffbaff', 'O': 'ff9800', 'V': '1352ff', 'T': '40f4ff', 'P': 'a33aff', 'M': 'bf5c77', 'H': '058a00'}


def rgb(code):
    return tuple(int(code[i:i + 2], 16) for i in (0, 2, 4))


def distance(a, b):
    return sum((x - y) ** 2 for x, y in zip(rgb(a), rgb(b)))


def map_palette(rows, contrast=False, preferred=None):
    counts = Counter("".join(rows))
    counts.pop(".", None)
    used = {}
    for color in sorted(counts, key=lambda c: (-counts[c], c)):
        choices = [c for c in PALETTE if c not in used.values()]
        distinct = [c for c in choices if all(distance(PALETTE[c], PALETTE[d]) >= 95**2 for d in used.values())]
        options = distinct if contrast and distinct else choices
        if preferred is not None:
            desired = preferred.get(color, color)
            target = PALETTE.get(desired, SOURCE_PALETTE[color])
        else:
            target = SOURCE_PALETTE[color]
        used[color] = min(options, key=lambda c: distance(target, PALETTE[c]))
    return used


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = ["# Сгенерировано tools/make_levels.py — не редактируй руками.",
           "class_name Levels", "", "const LIST := ["]
    rendered = []
    for i, (name, fn) in enumerate(LEVELS[:39] + [("Гонка · Горный закат", mountain_sunset)] + THEMED_LEVELS):
        lighting = []
        if i >= 39:
            rows, lighting = themed_mosaic(i - len(LEVELS), fn, with_light=True)
        elif name in FIGURES:
            rows = render(fit(fn()), FIGURE_SIZES[i // 10], name)
        else:
            rows = render(fn(), SIZES[i // 10], name)
        translation = str.maketrans({ch: cycle[(j + 1) % len(cycle)]
                                     for cycle in ART_PALETTES.get(name, ()) for j, ch in enumerate(cycle)})
        rows = [row.translate(translation) for row in rows]
        order = []
        if i < 39:
            colors = map_palette(rows)
            order = [colors[c.translate(translation)] for c in list(SOURCE_PALETTE)[:13]
                     if c.translate(translation) in colors]
            order.extend(c for c in colors.values() if c not in order)
            rows = [row.translate(str.maketrans(colors)) for row in rows]
        rendered.append((name, rows))
        out.append("\t{")
        out.append('\t\t"name": "%s",' % name)
        if name in FIGURES:
            out.append('\t\t"figure": true,')
        if order:
            out.append('\t\t"color_order": [%s],' % ", ".join('"%s"' % c for c in order))
        out.append('\t\t"map": [')
        out.extend('\t\t\t"%s",' % r for r in rows)
        out.append("\t\t],")
        if lighting:
            out.append('		"lighting": [')
            out.extend('			"%s",' % row for row in lighting)
            out.append("\t\t],")
        out.append("\t},")
    out.append("]")
    with open(os.path.join(root, "scripts", "levels.gd"), "w") as f:
        f.write("\n".join(out) + "\n")

    if len(sys.argv) > 1:
        from PIL import Image, ImageDraw
        cell, cols = 12, 5
        size = max(len(r) for _, r in rendered) * cell + 30
        img = Image.new("RGB", (cols * size, math.ceil(len(rendered) / cols) * size), "#333250")
        d = ImageDraw.Draw(img)
        for i, (name, rows) in enumerate(rendered):
            ox, oy = (i % cols) * size, (i // cols) * size
            d.text((ox + 4, oy + 2), "%d" % (i + 1), fill="white")
            for r, row in enumerate(rows):
                for c, ch in enumerate(row):
                    if ch != ".":
                        d.rectangle([ox + c * cell, oy + 16 + r * cell, ox + c * cell + cell - 2,
                                     oy + 16 + r * cell + cell - 2], fill="#" + PALETTE[ch])
        img.save(os.path.join(sys.argv[1], "levels_preview.png"))


if __name__ == "__main__":
    main()
