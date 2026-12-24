"""Soru çözüm videosu örneği: dik üçgende hipotenüse ait kenarortay.
Her adım: (konuşma metni, animasyon). Ses önce EMA Lightning ile üretilir (narrate.py), süreler buradan okunur;
animasyon o süreye yayılır, ses Manim'in add_sound'u ile aynı ana yerleştirilir."""
import json
from pathlib import Path

from manim import *

HERE = Path(__file__).parent
AUDIO = HERE / "audio" / "soru1"
FONT = "DejaVu Sans"
BG = "#0f1020"
ACC = "#a78bfa"
ORANGE = "#f97316"
GREEN = "#34d399"
BLUE_ = "#60a5fa"

# Konuşma metinleri: harfler okunduğu gibi yazılır (a be, be ce), formüller sözle.
STEPS = [
    "Merhaba! Bugün bir dik üçgen sorusu çözüyoruz. Soruyu birlikte okuyalım.",
    "A be ce üçgeninde, be açısı doksan derece. A be kenarı altı, be ce kenarı sekiz birim. "
    "De noktası, a ce kenarının orta noktası. Be de uzunluğu kaçtır?",
    "Önce şekli çizelim. Be köşesinde dik açı var, kısa kenarlar altı ve sekiz.",
    "İlk iş hipotenüsü bulmak. Pisagor teoremine göre, a cenin karesi, altının karesi artı sekizin karesi.",
    "Otuz altı artı altmış dört, yüz eder. Yüzün karekökü on. Yani hipotenüs, on birim.",
    "De, a cenin orta noktası. O hâlde a de ve de ce, beşer birim.",
    "Şimdi püf noktası. Dik üçgende hipotenüs, çevrel çemberin çapıdır. "
    "De merkezli, yarıçapı beş olan çember, a, be ve ce köşelerinin üçünden de geçer.",
    "Be de de bu çemberin yarıçapı. Yani be de, beş birim. Doğru cevap ce şıkkı.",
    "Kuralı aklına yaz: dik üçgende hipotenüse çizilen kenarortay, hipotenüsün yarısına eşittir. Bir dahaki soruda görüşmek üzere!",
]


def dur(i: int) -> float:
    meta = json.loads((AUDIO / "durations.json").read_text())
    return meta[i]


def T(s, size=30, color=WHITE, weight=NORMAL):
    return Text(s, font=FONT, font_size=size, color=color, weight=weight)


class Soru1(Scene):
    def step(self, i, *anims, run=None):
        """Adım i'nin sesini başlat, animasyonları oynat, sesin sonuna kadar bekle."""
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
        # Başlık
        tag = T("TYT GEOMETRİ • DİK ÜÇGEN", 22, ACC, BOLD).to_edge(UP, buff=0.4)
        title = T("Hipotenüse ait kenarortay", 40, WHITE, BOLD).next_to(tag, DOWN, buff=0.2)
        self.step(0, FadeIn(tag, shift=DOWN * 0.2), Write(title))

        # Soru metni
        q = VGroup(
            T("ABC üçgeninde m(B) = 90°, |AB| = 6, |BC| = 8.", 28),
            T("D noktası [AC] kenarının orta noktasıdır.", 28),
            T("Buna göre |BD| kaç birimdir?", 28, ORANGE, BOLD),
        ).arrange(DOWN, aligned_edge=LEFT, buff=0.25)
        choices = VGroup(*[T(c, 26) for c in ["A) 4", "B) 4,5", "C) 5", "D) 6", "E) 7"]]).arrange(RIGHT, buff=0.7)
        box = VGroup(q, choices).arrange(DOWN, buff=0.5).next_to(title, DOWN, buff=0.6)
        self.step(1, FadeIn(q, shift=UP * 0.2), FadeIn(choices, shift=UP * 0.2))

        # Şekil: B solda altta (dik açı), A yukarıda, C sağda. Ölçek 0,45.
        self.play(FadeOut(box), title.animate.scale(0.7).next_to(tag, DOWN, buff=0.12), run_time=0.8)
        k = 0.6
        B = np.array([-5.7, -2.45, 0])
        A = B + np.array([0, 6 * k, 0])
        C = B + np.array([8 * k, 0, 0])
        tri = Polygon(A, B, C, color=BLUE_, stroke_width=5)
        right = RightAngle(Line(B, C), Line(B, A), length=0.3, color=BLUE_, quadrant=(1, 1))
        lA = T("A", 28, WHITE, BOLD).next_to(A, UP, buff=0.15)
        lB = T("B", 28, WHITE, BOLD).next_to(B, DL, buff=0.12)
        lC = T("C", 28, WHITE, BOLD).next_to(C, DR, buff=0.12)
        s6 = T("6", 28, ORANGE, BOLD).next_to(Line(A, B), LEFT, buff=0.15)
        s8 = T("8", 28, ORANGE, BOLD).next_to(Line(B, C), DOWN, buff=0.15)
        self.step(2, Create(tri), AnimationGroup(Create(right), FadeIn(lA, lB, lC)), FadeIn(s6, s8))

        # Pisagor
        eq1 = MathTex(r"|AC|^2", "=", "6^2", "+", "8^2", font_size=48).move_to(np.array([3.3, 1.2, 0]))
        hyp = Line(A, C, color=YELLOW, stroke_width=7)
        self.step(3, Create(hyp), Write(eq1))
        eq2 = MathTex(r"|AC|^2", "=", "36", "+", "64", "=", "100", font_size=48).move_to(eq1)
        eq3 = MathTex(r"|AC|", "=", "10", font_size=56, color=YELLOW).next_to(eq2, DOWN, buff=0.5)
        s10 = T("10", 28, YELLOW, BOLD).next_to(Line(A, C).get_center(), UR, buff=0.12)
        self.step(4, TransformMatchingTex(eq1, eq2), AnimationGroup(Write(eq3), FadeIn(s10)))

        # Orta nokta
        D = (A + C) / 2
        dot = Dot(D, color=GREEN, radius=0.09)
        lD = T("D", 28, GREEN, BOLD).next_to(D, UR, buff=0.1)
        ad = Line(A, D, color=GREEN, stroke_width=7)
        dc = Line(D, C, color=GREEN, stroke_width=7)
        five1 = T("5", 26, GREEN, BOLD).next_to(ad.get_center(), RIGHT + UP * 0.6, buff=0.15)
        five2 = T("5", 26, GREEN, BOLD).next_to(dc.get_center(), RIGHT + UP * 0.6, buff=0.15)
        eq4 = MathTex(r"|AD| = |DC| = 5", font_size=48, color=GREEN).next_to(eq3, DOWN, buff=0.5)
        self.step(5, AnimationGroup(FadeIn(dot, scale=2), FadeIn(lD)), AnimationGroup(FadeOut(s10), Create(ad), Create(dc), FadeIn(five1, five2)), Write(eq4))

        # Çevrel çember
        r = np.linalg.norm(A - D)
        circ = Circle(radius=r, color=ACC, stroke_width=4).move_to(D)
        flash = VGroup(*[Dot(P, color=ACC, radius=0.11) for P in (A, B, C)])
        self.step(6, Create(circ), LaggedStart(*[Indicate(x, color=ACC, scale_factor=1.8) for x in flash], lag_ratio=0.3))

        # BD = 5
        bd = Line(B, D, color=ORANGE, stroke_width=8)
        bd5 = T("5", 30, ORANGE, BOLD).next_to(bd.get_center(), DOWN + RIGHT * 0.3, buff=0.12)
        ans = MathTex(r"|BD| = 5", font_size=64, color=ORANGE).next_to(eq4, DOWN, buff=0.6)
        frame = SurroundingRectangle(ans, color=ORANGE, buff=0.2, corner_radius=0.15)
        cevap = T("Cevap: C", 32, ORANGE, BOLD).next_to(frame, DOWN, buff=0.3)
        self.step(7, Create(bd), AnimationGroup(FadeIn(bd5), Write(ans)), AnimationGroup(Create(frame), FadeIn(cevap, shift=UP * 0.2)))

        # Kural
        everything = Group(*self.mobjects)
        rule = VGroup(
            T("KURAL", 24, ACC, BOLD),
            T("Dik üçgende hipotenüse ait kenarortay,", 34, WHITE, BOLD),
            T("hipotenüsün yarısına eşittir.", 34, WHITE, BOLD),
            MathTex(r"|BD| = \frac{|AC|}{2}", font_size=60, color=YELLOW),
        ).arrange(DOWN, buff=0.3)
        self.step(8, FadeOut(everything), FadeIn(rule, shift=UP * 0.3))
        self.wait(0.5)
