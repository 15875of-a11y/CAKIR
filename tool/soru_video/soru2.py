"""Soru çözüm videosu: köşegenleri dik kesişen dörtgende çevre.
ABCD dörtgen, [AC] ⊥ [BD], |AD| = 5, |BC| = 6, |AB| = x, |DC| = y, x·y = 30. Çevre(ABCD) = ?"""
import json
from pathlib import Path

from manim import *

HERE = Path(__file__).parent
AUDIO = HERE / "audio" / "soru2"
FONT = "DejaVu Sans"
BG = "#0f1020"
ACC = "#a78bfa"
ORANGE = "#f97316"
GREEN = "#34d399"
BLUE_ = "#60a5fa"
PINK = "#f472b6"

STEPS = [
    "Merhaba! Bugün köşegenleri dik kesişen bir dörtgen sorusu çözüyoruz.",
    "A be ce de dörtgeninde, a ce ve be de köşegenleri birbirine dik. A de beş, be ce altı santimetre. "
    "A be kenarına iks, de ce kenarına ye diyelim. İks çarpı ye, otuz. Dörtgenin çevresi kaç santimetredir?",
    "Önce şekli çizelim. Köşegenler, o noktasında dik kesişiyor.",
    "Köşegenler dörtgeni dört dik üçgene ayırır. Dörtgenin her kenarı, bu dik üçgenlerden birinin hipotenüsü.",
    "Her üçgene Pisagor yazalım. Sağ taraftaki dört eşitliğe bak: her parçanın karesi, tam iki kez geçiyor.",
    "O yüzden karşılıklı kenarların karelerinin toplamı eşit çıkar. İks kare artı ye kare, "
    "beşin karesi artı altının karesine eşit. Yani altmış bir.",
    "İks çarpı ye otuzdu. İks artı yenin karesini açalım. İks kare artı ye kare, artı iki iks ye. "
    "Bu da altmış bir artı altmış, yüz yirmi bir eder.",
    "Yüz yirmi birin karekökü on bir. Demek ki iks artı ye, on bir.",
    "Çevre, beş artı altı artı on bir. Cevap, yirmi iki santimetre.",
    "Kuralı aklına yaz: köşegenleri dik olan dörtgende, karşılıklı kenarların karelerinin toplamı eşittir. "
    "Bir sonraki soruda görüşmek üzere!",
]


def dur(i: int) -> float:
    return json.loads((AUDIO / "durations.json").read_text())[i]


def T(s, size=30, color=WHITE, weight=NORMAL):
    return Text(s, font=FONT, font_size=size, color=color, weight=weight)


def M(s, size=44, color=WHITE):
    return MathTex(s, font_size=size, color=color)


class Soru2(Scene):
    def step(self, i, *anims, run=None):
        d = dur(i)
        self.add_sound(str(AUDIO / f"{i}.wav"))
        used = 0.0
        for a in anims:
            rt = run or min(1.6, max(0.6, d / max(len(anims), 1) * 0.6))
            self.play(a, run_time=rt)
            used += rt
        self.wait(max(0.3, d - used + 0.25))

    def construct(self):
        self.camera.background_color = BG
        tag = T("TYT GEOMETRİ • DÖRTGENLER", 22, ACC, BOLD).to_edge(UP, buff=0.4)
        title = T("Köşegenleri dik dörtgen", 40, WHITE, BOLD).next_to(tag, DOWN, buff=0.2)
        self.step(0, FadeIn(tag, shift=DOWN * 0.2), Write(title))

        q = VGroup(
            T("ABCD dörtgeninde [AC] ⊥ [BD].", 28),
            T("|AD| = 5 cm, |BC| = 6 cm, |AB| = x, |DC| = y", 28),
            T("x · y = 30", 28),
            T("Buna göre Çevre(ABCD) kaç cm'dir?", 28, ORANGE, BOLD),
        ).arrange(DOWN, aligned_edge=LEFT, buff=0.25)
        q.next_to(title, DOWN, buff=0.7)
        self.step(1, FadeIn(q[:3], shift=UP * 0.2), FadeIn(q[3], shift=UP * 0.2))

        # Şekil: O merkezde. OA = OC = 3, OB = √27, OD = 4 (verilenlerle tutarlı ölçüler).
        self.play(FadeOut(q), title.animate.scale(0.7).next_to(tag, DOWN, buff=0.12), run_time=0.8)
        s = 0.74
        O = np.array([-3.35, -0.4, 0])
        A = O + s * np.array([0, 3, 0])
        C = O + s * np.array([0, -3, 0])
        B = O + s * np.array([27 ** 0.5, 0, 0])
        D = O + s * np.array([-4, 0, 0])
        quad = Polygon(A, B, C, D, color=BLUE_, stroke_width=5)
        ac = DashedLine(A, C, color=GREY_B, stroke_width=3)
        bd = DashedLine(D, B, color=GREY_B, stroke_width=3)
        ra = RightAngle(Line(O, B), Line(O, A), length=0.25, color=GREY_B)
        lbl = VGroup(
            T("A", 28, WHITE, BOLD).next_to(A, UP, buff=0.12),
            T("B", 28, WHITE, BOLD).next_to(B, RIGHT, buff=0.12),
            T("C", 28, WHITE, BOLD).next_to(C, DOWN, buff=0.12),
            T("D", 28, WHITE, BOLD).next_to(D, LEFT, buff=0.12),
        )
        lO = T("O", 22, GREY_B, BOLD).next_to(O, DL, buff=0.08)
        mid = lambda P, Q: (P + Q) / 2
        out = lambda P, Q: normalize(mid(P, Q) - O)
        sx = T("x", 30, PINK, BOLD).move_to(mid(A, B) + out(A, B) * 0.35)
        sy = T("y", 30, PINK, BOLD).move_to(mid(D, C) + out(D, C) * 0.35)
        s5 = T("5", 30, ORANGE, BOLD).move_to(mid(A, D) + out(A, D) * 0.35)
        s6 = T("6", 30, ORANGE, BOLD).move_to(mid(B, C) + out(B, C) * 0.35)
        self.step(2, Create(quad), AnimationGroup(FadeIn(lbl), FadeIn(s5, s6, sx, sy)),
                  AnimationGroup(Create(ac), Create(bd), Create(ra), FadeIn(lO)))

        # Dört dik üçgen
        cols = [PINK, ORANGE, PINK, ORANGE]
        tris = VGroup(*[Polygon(O, P, Q, stroke_width=0, fill_color=c, fill_opacity=0.28)
                        for (P, Q), c in zip([(A, B), (B, C), (C, D), (D, A)], cols)])
        self.step(3, LaggedStart(*[FadeIn(t) for t in tris], lag_ratio=0.35),
                  LaggedStart(*[Indicate(x, scale_factor=1.5) for x in (sx, s6, sy, s5)], lag_ratio=0.25))

        # Pisagor dört kez
        X0 = 3.85
        rows = VGroup(
            M(r"x^2 = |OA|^2 + |OB|^2", 46, PINK),
            M(r"y^2 = |OC|^2 + |OD|^2", 46, PINK),
            M(r"5^2 = |OA|^2 + |OD|^2", 46, ORANGE),
            M(r"6^2 = |OB|^2 + |OC|^2", 46, ORANGE),
        ).arrange(DOWN, buff=0.35).move_to(np.array([X0, 0.6, 0]))
        self.step(4, LaggedStart(*[Write(r) for r in rows], lag_ratio=0.5), run=2.4)

        # Karşılıklı kenarlar
        key = M(r"x^2 + y^2 = 5^2 + 6^2", 48).move_to(np.array([X0, 1.9, 0]))
        e61 = M(r"x^2 + y^2 = 61", 52, YELLOW).next_to(key, DOWN, buff=0.45)
        self.step(5, AnimationGroup(FadeOut(tris), ReplacementTransform(rows, key)), Write(e61))

        # (x+y)^2
        sq = M(r"(x+y)^2 = x^2 + y^2 + 2xy", 44).next_to(e61, DOWN, buff=0.5)
        sq2 = M(r"(x+y)^2 = 61 + 60 = 121", 44).move_to(sq)
        self.step(6, Write(sq), TransformMatchingTex(sq, sq2))

        sum_ = M(r"x + y = 11", 54, PINK).next_to(sq2, DOWN, buff=0.45)
        self.step(7, Write(sum_), Indicate(sum_, color=PINK))

        per = M(r"\text{Çevre} = 5 + 6 + 11 = 22", 50, ORANGE).next_to(sum_, DOWN, buff=0.55)
        box = SurroundingRectangle(per, color=ORANGE, buff=0.18, corner_radius=0.15)
        ans = T("Cevap: 22 cm", 32, ORANGE, BOLD).next_to(box, DOWN, buff=0.25)
        self.step(8, Write(per), AnimationGroup(Create(box), FadeIn(ans, shift=UP * 0.2), quad.animate.set_stroke(ORANGE, 7)))

        everything = Group(*self.mobjects)
        rule = VGroup(
            T("KURAL", 24, ACC, BOLD),
            T("Köşegenleri dik dörtgende", 34, WHITE, BOLD),
            T("karşılıklı kenarların kareleri toplamı eşittir.", 34, WHITE, BOLD),
            M(r"|AB|^2 + |CD|^2 = |AD|^2 + |BC|^2", 54, YELLOW),
        ).arrange(DOWN, buff=0.32)
        self.step(9, FadeOut(everything), FadeIn(rule, shift=UP * 0.3))
        self.wait(0.5)
