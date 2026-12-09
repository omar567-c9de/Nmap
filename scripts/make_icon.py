# Dibuja el logo de Nmapz (radar con puertos detectados)
# y lo instala como icono de la app.
import math
import os

from PIL import Image, ImageDraw

S = 1024
C = S // 2

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)

# Fondo redondeado oscuro
d.rounded_rectangle((0, 0, S, S), radius=230, fill=(8, 14, 11, 255))

# Anillos del radar
for r in (410, 300, 190, 80):
    d.ellipse((C - r, C - r, C + r, C + r), outline=(28, 120, 56, 255), width=12)

# Cruz del radar
d.line((C, 90, C, S - 90), fill=(28, 120, 56, 255), width=8)
d.line((90, C, S - 90, C), fill=(28, 120, 56, 255), width=8)

# Barrido del radar
ang = math.radians(-50)
ex = C + 410 * math.cos(ang)
ey = C + 410 * math.sin(ang)
d.line((C, C, ex, ey), fill=(48, 209, 88, 255), width=18)

# Puertos detectados: verdes y uno critico en rojo
dots = [
    (C + 190, C - 150, (48, 209, 88, 255), 34),
    (C - 230, C - 90, (48, 209, 88, 255), 30),
    (C - 120, C + 250, (255, 69, 58, 255), 40),
    (C + 260, C + 170, (255, 159, 10, 255), 32),
]
for x, y, col, r in dots:
    d.ellipse((x - r, y - r, x + r, y + r), fill=col)

# Centro
d.ellipse((C - 26, C - 26, C + 26, C + 26), fill=(48, 209, 88, 255))

os.makedirs("assets", exist_ok=True)
img.save("assets/logo.png")

# Iconos de Android
sizes = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}
base = "android/app/src/main/res"
for folder, px in sizes.items():
    path = os.path.join(base, folder)
    if os.path.isdir(path):
        img.resize((px, px), Image.LANCZOS).save(os.path.join(path, "ic_launcher.png"))
        print("Icono listo:", folder) 
