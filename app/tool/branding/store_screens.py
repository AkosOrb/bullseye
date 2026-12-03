# Áruházi képernyőképek (1080x1920) a tool/screens képeiből, az app arculatával.
#   python3 tool/branding/store_screens.py <kimeneti mappa>
import sys
from PIL import Image, ImageDraw, ImageFont
INK=(22,17,11); CREAM=(246,239,213); OR=(234,125,84); TAUPE=(165,147,125); RAISED=(36,29,22)
F='assets/fonts/SpaceGrotesk_700Bold.ttf'; FM='assets/fonts/SpaceGrotesk_500Medium.ttf'
SHOTS=[
  ('02_sheet.png','Fotózd le.\nPontozza.','Felismeri a lövéseket és kiszámolja a pontot.'),
  ('03_sheet_selected.png','Te döntesz\na határesetnél.','Húzd, töröld, írd felül – az összeg azonnal frissül.'),
  ('08_target_zoom.png','Hova húz\na csoport?','Eltolódás MOA-ban 15 és 25 méterre, célzási javaslattal.'),
  ('15_jelentes_lap.png','Nyomtatható\njelentés.','PDF a jelölt lappal, táblázattal, szórásmintával.'),
  ('06_stats.png','Lásd a\nfejlődést.','Edzések, átlagok, grafikon és rangsor.'),
]
out=sys.argv[1]
W,H=1080,1920
for i,(src,head,sub) in enumerate(SHOTS,1):
    im=Image.new('RGB',(W,H),INK); d=ImageDraw.Draw(im)
    d.text((80,110),'BULLSEYE',font=ImageFont.truetype(F,30),fill=OR,spacing=0)
    d.multiline_text((80,170),head,font=ImageFont.truetype(F,96),fill=CREAM,spacing=8)
    d.multiline_text((80,410),sub,font=ImageFont.truetype(FM,38),fill=TAUPE)
    shot=Image.open(f'tool/screens/{src}').convert('RGB')
    top=520; maxh=H-top-80; maxw=W-160
    s=min(maxw/shot.width, maxh/shot.height); sw,sh=int(shot.width*s),int(shot.height*s)
    shot=shot.resize((sw,sh),Image.LANCZOS)
    x=(W-sw)//2
    frame=Image.new('L',(sw,sh),0); ImageDraw.Draw(frame).rounded_rectangle([0,0,sw-1,sh-1],radius=36,fill=255)
    d.rounded_rectangle([x-10,top-10,x+sw+9,top+sh+9],radius=44,fill=RAISED)
    im.paste(shot,(x,top),frame)
    im.save(f'{out}/play_kepernyo_{i}.png')
