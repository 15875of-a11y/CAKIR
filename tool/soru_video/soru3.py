"""Köşegenleri dik dörtgen: önce merak (şekil değişir, eşitlik değişmez), sonra ispat, sonra soru.
Stil: krem arka plan, bordo çizgi, renk kodlu parçalar, ekranda tek fikir, eski satırlar yukarıda gri küçülür."""
import json
from pathlib import Path

from manim import *

HERE = Path(__file__).parent
AUDIO = HERE / "audio" / "soru3"
FONT = "Liberation Sans"
BG = "#ece7dc"
INK = "#3a3634"
GREYT = "#9a928a"
LINE_C = "#8a4e44"
RED_ = "#d5433c"
BLUE_ = "#3d74c5"
GREEN_ = "#4f9a58"
ORANGE_ = "#e3892b"

STEPS = [
    "Köşegenleri birbirine dik olan bir dörtgen çizelim.",
    "Karşılıklı kenarların karelerini toplayalım. Kırmızılar bir çift, maviler bir çift.",
    "Şimdi köşeleri oynatalım. Şekil değişiyor, iki toplam hep eşit kalıyor. Neden?",
    "Köşegenler, dörtgeni dört dik üçgene böler. Ortadan köşelere giden dört parçaya, pe, re, se ve te diyelim.",
    "Her kenar, bir dik üçgenin hipotenüsü. Abe kare, pe kare artı re kare. Cede kare, se kare artı te kare.",
    "Öbür çift için de aynısı. Ade kare, pe kare artı te kare. Bece kare, re kare artı se kare.",
    "İki toplamda da aynı dört kare var. Sırası farklı, toplam aynı.",
    "Kural bu: köşegenler dikse, karşılıklı kenarların kareleri toplamı eşittir.",
    "Şimdi soruya dönelim. Ade beş, bece altı santimetre. Diğer iki kenar iks ve ye, ve iks çarpı ye otuz. Çevre kaç?",
    "Kuraldan, iks kare artı ye kare, beşin karesi artı altının karesi. Yani altmış bir.",
    "İks artı yenin karesini açalım. İks kare artı ye kare, artı iki iks ye. Altmış bir artı altmış, yüz yirmi bir.",
    "Yüz yirmi birin karekökü on bir. Demek ki iks artı ye, on bir.",
    "Şimdi çevreyi yürüyerek toplayalım. Beş, altı, ve iks artı ye, on bir. Toplam, yirmi iki santimetre.",
]


def dur(i):
    return json.loads((AUDIO / "durations.json").read_text())[i]


def T(s, size=36, color=INK, t2c=None, weight=NORMAL):
    return Text(s, font=FONT, font_size=size, color=color, t2c=t2c or {}, weight=weight)


class Soru3(Scene):
    def step(self, i, *anims, run=None, tail=0.25):
        d = dur(i)
        self.add_sound(str(AUDIO / f"{i}.wav"))
        used = 0.0
        for a in anims:
            rt = run or min(1.6, max(0.6, d / max(len(anims), 1) * 0.6))
            self.play(a, run_time=rt)
            used += rt
        self.wait(max(0.2, d - used + tail))

    def construct(self):
        self.camera.background_color = BG
        u = 0.62
        O = np.array([-3.5, -0.35, 0])
        ta, tb, tc, td = (ValueTracker(v) for v in (3.0, 4.0, 2.2, 4.4))

        def P():
            return (O + u * np.array([0, ta.get_value(), 0]), O + u * np.array([tb.get_value(), 0, 0]),
                    O + u * np.array([0, -tc.get_value(), 0]), O + u * np.array([-td.get_value(), 0, 0]))

        side_col = {"AB": RED_, "CD": RED_, "AD": BLUE_, "BC": BLUE_}
        pairs = {"AB": (0, 1), "BC": (1, 2), "CD": (2, 3), "AD": (3, 0)}

        def side(k):
            return always_redraw(lambda: Line(P()[pairs[k][0]], P()[pairs[k][1]], color=side_col[k], stroke_width=6))

        sides = VGroup(*[side(k) for k in ("AB", "BC", "CD", "AD")])
        diag = always_redraw(lambda: VGroup(Line(P()[0], P()[2], color=LINE_C, stroke_width=2.5),
                                            Line(P()[3], P()[1], color=LINE_C, stroke_width=2.5)))
        mark = always_redraw(lambda: Square(0.22, color=LINE_C, stroke_width=2.5).move_to(O + np.array([0.11, 0.11, 0])))

        def vlabels():
            A, B, C, D = P()
            return VGroup(T("A", 30).next_to(A, UP, 0.12), T("B", 30).next_to(B, RIGHT, 0.12),
                          T("C", 30).next_to(C, DOWN, 0.12), T("D", 30).next_to(D, LEFT, 0.12))

        labels = always_redraw(vlabels)

        # 0: çizim
        self.step(0, Create(diag), AnimationGroup(Create(mark), *[Create(s) for s in sides]), FadeIn(labels))

        # 1: iki toplam, canlı
        def total():
            return round(sum(t.get_value() ** 2 for t in (ta, tb, tc, td)))

        X0 = 3.4
        row1 = always_redraw(lambda: T(f"AB² + CD² = {total()}", 40, RED_).move_to(np.array([X0, 0.7, 0])))
        row2 = always_redraw(lambda: T(f"AD² + BC² = {total()}", 40, BLUE_).move_to(np.array([X0, -0.4, 0])))
        self.step(1, Indicate(sides, color=RED_, scale_factor=1.0), FadeIn(row1, shift=UP * 0.2), FadeIn(row2, shift=UP * 0.2))

        # 2: şekil oynar, toplam eşit kalır
        d2 = dur(2)
        self.add_sound(str(AUDIO / "2.wav"))
        for vals in ((4.2, 2.4, 3.0, 2.6), (2.0, 5.0, 3.8, 3.2), (3.0, 3.6, 2.4, 4.0)):
            self.play(*[t.animate.set_value(v) for t, v in zip((ta, tb, tc, td), vals)], run_time=d2 * 0.28,
                      rate_func=smooth)
        why = T("Neden?", 44, RED_, weight=BOLD).move_to(np.array([X0, -1.6, 0]))
        self.play(FadeIn(why, scale=1.2), run_time=0.4)
        self.wait(max(0.2, d2 * 0.16 - 0.15))

        # 3: dört parça
        self.play(FadeOut(row1), FadeOut(row2), FadeOut(why), run_time=0.5)
        for k in side_col:
            side_col[k] = LINE_C
        pc = [RED_, BLUE_, GREEN_, ORANGE_]
        names = ["p", "r", "s", "t"]
        parts = always_redraw(lambda: VGroup(*[Line(O, X, color=c, stroke_width=7) for X, c in zip(P(), pc)]))

        def plabels():
            A, B, C, D = P()
            off = [LEFT * 0.25, UP * 0.25, RIGHT * 0.25, DOWN * 0.25]
            return VGroup(*[T(n, 30, c, weight=BOLD).move_to((O + X) / 2 + o) for n, X, c, o in zip(names, (A, B, C, D), pc, off)])

        plab = always_redraw(plabels)
        self.step(3, Create(parts), FadeIn(plab))

        C2 = {"p²": RED_, "r²": BLUE_, "s²": GREEN_, "t²": ORANGE_}
        e1 = T("AB² = p² + r²", 40, t2c=C2)
        e2 = T("CD² = s² + t²", 40, t2c=C2)
        g1 = VGroup(e1, e2).arrange(DOWN, buff=0.4).move_to(np.array([X0, 1.0, 0]))
        hl = lambda k: Line(P()[pairs[k][0]], P()[pairs[k][1]], color=INK, stroke_width=9)
        self.step(4, AnimationGroup(ShowPassingFlash(hl("AB"), time_width=1), Write(e1)),
                  AnimationGroup(ShowPassingFlash(hl("CD"), time_width=1), Write(e2)))

        e3 = T("AD² = p² + t²", 40, t2c=C2)
        e4 = T("BC² = r² + s²", 40, t2c=C2)
        g2 = VGroup(e3, e4).arrange(DOWN, buff=0.4).next_to(g1, DOWN, buff=0.7)
        self.step(5, AnimationGroup(ShowPassingFlash(hl("AD"), time_width=1), Write(e3)),
                  AnimationGroup(ShowPassingFlash(hl("BC"), time_width=1), Write(e4)))

        # 6: aynı dört kare
        s1 = T("AB² + CD² = p² + r² + s² + t²", 36, t2c=C2)
        s2 = T("AD² + BC² = p² + t² + r² + s²", 36, t2c=C2)
        s2b = T("AD² + BC² = p² + r² + s² + t²", 36, t2c=C2)
        sg = VGroup(s1, s2).arrange(DOWN, buff=0.6).move_to(np.array([X0, 0.3, 0]))
        s2b.move_to(s2)
        self.step(6, AnimationGroup(ReplacementTransform(g1, s1), ReplacementTransform(g2, s2)),
                  FadeTransform(s2, s2b))

        # 7: kural
        rule = T("AB² + CD² = AD² + BC²", 44, weight=BOLD).move_to(np.array([X0, 0.4, 0]))
        sub = T("köşegenler dikse", 30, GREYT).next_to(rule, DOWN, buff=0.3)
        box = SurroundingRectangle(VGroup(rule, sub), color=LINE_C, buff=0.3, corner_radius=0.12)
        self.step(7, AnimationGroup(FadeOut(s1, shift=UP * 0.3), FadeOut(s2b, shift=UP * 0.3)), Write(rule),
                  AnimationGroup(FadeIn(sub), Create(box)))

        # 8: soruya dönüş — şekil sorunun ölçülerine geçer (OA = OC = 3, OB = √27, OD = 4)
        top = VGroup(rule.copy(), sub.copy())
        mini = T("kural: AB² + CD² = AD² + BC²", 24, GREYT).to_edge(UP, buff=0.35)
        self.add_sound(str(AUDIO / "8.wav"))
        d8 = dur(8)
        self.play(ReplacementTransform(VGroup(rule, sub, box), mini), FadeOut(parts), FadeOut(plab), run_time=0.9)
        side_col.update({"AD": BLUE_, "BC": BLUE_, "AB": RED_, "CD": RED_})
        self.play(*[t.animate.set_value(v) for t, v in zip((ta, tb, tc, td), (3.0, 27 ** 0.5, 3.0, 4.0))], run_time=1.2)

        def slabels():
            A, B, C, D = P()
            mid = lambda X, Y, s=0.38: (X + Y) / 2 + normalize((X + Y) / 2 - O) * s
            return VGroup(T("5", 34, BLUE_, weight=BOLD).move_to(mid(A, D)), T("6", 34, BLUE_, weight=BOLD).move_to(mid(B, C)),
                          T("x", 34, RED_, weight=BOLD).move_to(mid(A, B)), T("y", 34, RED_, weight=BOLD).move_to(mid(C, D)))

        sl = slabels()
        given = T("x · y = 30", 40).move_to(np.array([X0, 1.0, 0]))
        ask = T("Çevre = ?", 44, LINE_C, weight=BOLD).next_to(given, DOWN, buff=0.5)
        self.play(FadeIn(sl[:2], scale=1.3), run_time=0.8)
        self.play(FadeIn(sl[2:], scale=1.3), Write(given), run_time=1.0)
        self.play(FadeIn(ask, shift=UP * 0.2), run_time=0.6)
        self.wait(max(0.2, d8 - 4.5 + 0.25))

        # 9: x² + y² = 61
        f1 = T("x² + y² = 5² + 6²", 42, t2c={"x²": RED_, "y²": RED_, "5²": BLUE_, "6²": BLUE_})
        f2 = T("x² + y² = 61", 46, t2c={"x²": RED_, "y²": RED_})
        f1.move_to(np.array([X0, 0.4, 0]))
        f2.move_to(f1)
        hdr1 = T("x · y = 30", 24, GREYT).next_to(mini, DOWN, buff=0.12)
        self.step(9, AnimationGroup(ReplacementTransform(given, hdr1), FadeOut(ask)), Write(f1),
                  FadeTransform(f1, f2))

        # 10: (x+y)²
        hdr2 = T("x² + y² = 61", 24, GREYT).next_to(hdr1, DOWN, buff=0.1)
        g = T("(x + y)² = x² + y² + 2xy", 40).move_to(np.array([X0, 0.6, 0]))
        g2_ = T("(x + y)² = 61 + 60", 40).move_to(g)
        g3 = T("(x + y)² = 121", 46, weight=BOLD).move_to(g)
        self.step(10, AnimationGroup(ReplacementTransform(f2, hdr2), Write(g)), FadeTransform(g, g2_),
                  FadeTransform(g2_, g3))

        # 11: x + y = 11
        h = T("x + y = 11", 56, RED_, weight=BOLD).next_to(g3, DOWN, buff=0.6)
        self.step(11, Write(h), Circumscribe(h, color=RED_, fade_out=True))

        # 12: çevrede yürüyüş + biriken şerit
        d12 = dur(12)
        self.add_sound(str(AUDIO / "12.wav"))
        self.play(FadeOut(g3), ReplacementTransform(h, T("x + y = 11", 24, GREYT).next_to(hdr2, DOWN, buff=0.1)), run_time=0.7)
        A, B, C, D = P()
        k = 0.24  # şerit ölçeği: 1 cm
        bar0 = np.array([X0 - 11 * k, 0.2, 0])
        walker = Dot(D, color=INK, radius=0.1)
        self.add(walker)
        lens = [("5", D, A, 5, BLUE_), ("x", A, B, 6, RED_), ("6", B, C, 6, BLUE_), ("y", C, D, 5, RED_)]
        pieces, x = [], bar0[0]
        for name, X, Y, L, col in lens:
            seg = Line(X, Y, color=INK, stroke_width=10)
            r = Rectangle(width=L * k, height=0.42, fill_color=col, fill_opacity=0.85, stroke_width=0)
            r.move_to(np.array([x + L * k / 2, bar0[1], 0]))
            lab = T(name, 26, WHITE, weight=BOLD).move_to(r)
            pieces.append(VGroup(r, lab))
            x += L * k
            self.play(MoveAlongPath(walker, Line(X, Y)), Create(seg), GrowFromEdge(r, LEFT), FadeIn(lab),
                      run_time=d12 * 0.12, rate_func=linear)
            self.add(seg)
        # x ve y yan yana gelir: 5 | 6 | x y
        order = [0, 2, 1, 3]
        x = bar0[0]
        targets = []
        for i in order:
            w = pieces[i][0].width
            targets.append(pieces[i].animate.move_to(np.array([x + w / 2, bar0[1], 0])))
            x += w
        self.play(*targets, FadeOut(walker), run_time=0.9)
        xy = VGroup(pieces[1], pieces[3])
        br = Brace(xy, DOWN, color=RED_)
        brl = T("11", 30, RED_, weight=BOLD).next_to(br, DOWN, buff=0.1)
        allbar = VGroup(*pieces)
        brt = Brace(allbar, UP, color=INK)
        tot = T("Çevre = 22 cm", 46, LINE_C, weight=BOLD).next_to(brt, UP, buff=0.15)
        self.play(GrowFromCenter(br), FadeIn(brl), run_time=0.7)
        self.play(GrowFromCenter(brt), Write(tot), run_time=1.0)
        self.wait(max(0.3, d12 - d12 * 0.48 - 3.3 + 0.4))
        self.wait(1.0)
