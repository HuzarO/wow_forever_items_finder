# Draws the Hoardseeker icon (original art): media/logo PNGs with a frame and the 64x64 in-game Icon.tga.
# Usage: python3 tools/icon/make_icon.py <output folder>   (needs Pillow)
import math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S=1024
def radial(size, inner, outer, center=None, radius=None):
    w,h=size; cx,cy=center or (w/2,h/2); r=radius or math.hypot(w,h)/2
    img=Image.new("RGBA",size)
    px=img.load()
    for y in range(h):
        for x in range(w):
            t=min(1,math.hypot(x-cx,y-cy)/r)
            px[x,y]=tuple(int(inner[i]+(outer[i]-inner[i])*t) for i in range(3))+(255,)
    return img
# background: deep teal-night radial, computed small then upscaled
bg=radial((128,128),(38,88,104),(8,16,26),center=(52,48),radius=110).resize((S,S),Image.BICUBIC)
d=ImageDraw.Draw(bg,"RGBA")
# soft treasure glow bottom
glow=Image.new("RGBA",(S,S),(0,0,0,0)); g=ImageDraw.Draw(glow)
g.ellipse((150,560,880,1080),fill=(255,190,60,150))
glow=glow.filter(ImageFilter.GaussianBlur(90)); bg=Image.alpha_composite(bg,glow); d=ImageDraw.Draw(bg,"RGBA")
# coin pile
import random; random.seed(7)
coins=[]
for row,(y,n,x0,x1) in enumerate([(880,9,120,900),(800,7,180,840),(725,5,250,760),(655,3,330,640)]):
    for i in range(n):
        x=x0+(x1-x0)*i/max(1,n-1)+random.uniform(-25,25)
        coins.append((x,y+random.uniform(-18,18)))
for (x,y) in sorted(coins,key=lambda c:c[1]):
    rw,rh=86,36
    d.ellipse((x-rw,y-rh+14,x+rw,y+rh+14),fill=(120,70,10,255))
    d.ellipse((x-rw,y-rh,x+rw,y+rh),fill=(232,172,48,255),outline=(150,90,15,255),width=6)
    d.ellipse((x-rw*0.62,y-rh*0.55,x+rw*0.62,y+rh*0.55),outline=(255,226,130,255),width=7)
# gem on top of pile
gx,gy=650,575
k=1.35
gem=[(gx-80*k,gy),(gx-40*k,gy-60*k),(gx+40*k,gy-60*k),(gx+80*k,gy),(gx,gy+95*k)]
d.polygon(gem,fill=(40,190,210,255),outline=(10,70,90,255))
d.polygon([(gx-40*k,gy-60*k),(gx+40*k,gy-60*k),(gx+22*k,gy),(gx-22*k,gy)],fill=(150,240,250,255))
d.polygon([(gx-80*k,gy),(gx-22*k,gy),(gx,gy+95*k)],fill=(25,140,170,255))
d.line(gem+[gem[0]],fill=(10,70,90,255),width=8,joint="curve")
# magnifier
cx,cy,R=600,360,215
lens=Image.new("RGBA",(S,S),(0,0,0,0)); l=ImageDraw.Draw(lens)
l.ellipse((cx-R,cy-R,cx+R,cy+R),fill=(190,235,255,70))
bg=Image.alpha_composite(bg,lens); d=ImageDraw.Draw(bg,"RGBA")
# handle
ang=math.radians(135); hx0,hy0=cx+math.cos(ang)*(R+30),cy+math.sin(ang)*(R+30)
hx1,hy1=cx+math.cos(ang)*(R+330),cy+math.sin(ang)*(R+330)
d.line((hx0,hy0,hx1,hy1),fill=(40,22,10,255),width=110)
d.line((hx0,hy0,hx1,hy1),fill=(118,64,28,255),width=84)
d.line((hx0+12,hy0-12,hx1+12,hy1-12),fill=(160,96,46,255),width=22)
# collar
cx0,cy0=cx+math.cos(ang)*(R+20),cy+math.sin(ang)*(R+20); cx1,cy1=cx+math.cos(ang)*(R+95),cy+math.sin(ang)*(R+95)
d.line((cx0,cy0,cx1,cy1),fill=(200,150,40,255),width=120)
# rim
d.ellipse((cx-R-34,cy-R-34,cx+R+34,cy+R+34),outline=(60,36,8,255),width=58)
d.ellipse((cx-R-30,cy-R-30,cx+R+30,cy+R+30),outline=(222,170,52,255),width=42)
d.arc((cx-R-26,cy-R-26,cx+R+26,cy+R+26),200,290,fill=(255,236,150,255),width=14)
# glint
d.arc((cx-R+40,cy-R+40,cx+R-40,cy+R-40),205,255,fill=(255,255,255,200),width=26)
d.ellipse((cx-R*0.5-22,cy-R*0.55-22,cx-R*0.5+22,cy-R*0.55+22),fill=(255,255,255,230))
# sparkle near gem
def star(x,y,s,a=255):
    d.polygon([(x,y-s),(x+s*0.22,y-s*0.22),(x+s,y),(x+s*0.22,y+s*0.22),(x,y+s),(x-s*0.22,y+s*0.22),(x-s,y),(x-s*0.22,y-s*0.22)],fill=(255,250,220,a))
star(740,500,44); star(800,640,34,220); star(200,700,28,200)
bg.resize((64,64),Image.LANCZOS).convert('RGBA').save(sys.argv[1]+'/Icon.tga')
# WoW style bevel frame
f=ImageDraw.Draw(bg,"RGBA")
for i,c in enumerate([(0,0,0,255),(70,56,30,255),(150,120,60,255),(40,30,15,255)]):
    f.rectangle((i*9,i*9,S-1-i*9,S-1-i*9),outline=c,width=9)
vign=Image.new("L",(S,S),0); ImageDraw.Draw(vign).rectangle((0,0,S,S),fill=0)
out=sys.argv[1]
bg.convert("RGB").save(out+"/hoardseeker-1024.png")
bg.resize((400,400),Image.LANCZOS).convert("RGB").save(out+"/hoardseeker-400.png")
small=bg.resize((64,64),Image.LANCZOS).convert("RGBA")
small.resize((256,256),Image.NEAREST).save(out+"/preview-64.png")
