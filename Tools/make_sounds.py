"""알림음 합성. 앱 전용이라 라이선스 걱정 없이 OS 알림과 앱에서 같이 쓴다.
python3 Tools/make_sounds.py → TheTimer/Resources/Sounds/*.wav"""
import math, struct, wave, os

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "TheTimer", "Resources", "Sounds")

def tone(freq, start, dur, partials, tau, amp=1.0, attack=0.004):
    """partials: [(배수, 세기, 감쇠배율)]"""
    return (freq, start, dur, partials, tau, amp, attack)

def render(notes, total):
    n = int(RATE * total)
    buf = [0.0] * n
    for freq, start, dur, partials, tau, amp, attack in notes:
        s0 = int(start * RATE)
        for i in range(int(dur * RATE)):
            t = i / RATE
            env = min(1.0, t / attack) * math.exp(-t / tau)
            v = 0.0
            for mult, gain, decay in partials:
                v += gain * math.exp(-t / (tau * decay)) * math.sin(2 * math.pi * freq * mult * t)
            j = s0 + i
            if j < n:
                buf[j] += amp * env * v
    peak = max(abs(x) for x in buf) or 1
    gain = 0.7 / peak  # 약 -3 dBFS
    # 끝 30ms 페이드아웃
    fade = int(0.03 * RATE)
    for k in range(fade):
        buf[n - 1 - k] *= k / fade
    return [x * gain for x in buf]

def save(name, samples):
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32767)) for x in samples))

warm = [(1, 1.0, 1.0), (2, 0.28, 0.6), (3, 0.08, 0.4)]
# 차임: 위로 올라가는 두 음
save("Chime", render([tone(1046.5, 0.0, 1.4, warm, 0.45), tone(1568.0, 0.16, 1.6, warm, 0.55)], 1.9))
# 종: 하나를 울린 맑은 종소리(비배음)
bell = [(1, 1.0, 1.0), (2.76, 0.42, 0.55), (5.40, 0.2, 0.35), (8.93, 0.1, 0.25)]
save("Bell", render([tone(880.0, 0.0, 2.6, bell, 0.9)], 2.7))
# 부드럽게: 낮고 둥근 마림바 느낌 두 번
soft = [(1, 1.0, 1.0), (4, 0.18, 0.15)]
save("Soft", render([tone(659.3, 0.0, 0.9, soft, 0.28), tone(783.99, 0.22, 1.0, soft, 0.3)], 1.3))
# 펄스: 짧은 디지털 신호 세 번
beep = [(1, 1.0, 1.0), (2, 0.12, 1.0)]
save("Pulse", render([tone(1760.0, k * 0.16, 0.09, beep, 0.2, attack=0.003) for k in range(3)], 0.62))
# 틱: 마지막 10초 카운트다운용 아주 짧은 소리
save("Tick", render([tone(2093.0, 0.0, 0.06, [(1, 1.0, 1.0)], 0.02, attack=0.002)], 0.08))
print("ok")
