from PIL import Image, ImageDraw
INK=(22,17,11); CREAM=(246,239,213); OR=(240,128,72); CORAL=(240,84,98)
# A Canva-ikon (DAHcrIs7d2M) vektoros mása: 447 px-es mintán mért arányok.
def icon(S=1024, bg=True, scale=1.0):
    N=S*4; im=Image.new('RGBA',(N,N),INK+(255,) if bg else (0,0,0,0)); d=ImageDraw.Draw(im)
    k=N/447*scale; c=N/2
    def P(x,y): return c+(x-223.5)*k, c+(y-223.5)*k
    def circ(cx,cy,r,fill=None,outline=None,w=0):
        d.ellipse([cx-r,cy-r,cx+r,cy+r],fill=fill,outline=outline,width=max(1,int(w)))
    for r in (171,118,63):
        circ(c,c,(r+10)*k,fill=CREAM); circ(c,c,(r-10)*k,fill=INK)
    circ(c,c,26*k,fill=OR)
    for x,y in ((171,164),(392,217),(160,341)):
        px,py=P(x,y)
        circ(px,py,18*k,fill=INK)
        circ(px,py,18*k,outline=CORAL,w=2.2*k)
        circ(px,py,11.5*k,fill=CORAL)
    return im.resize((S,S),Image.LANCZOS)
if __name__=='__main__':
    icon().save('icon_1024.png')
