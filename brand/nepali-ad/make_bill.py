# Fictional restaurant bill used as a prop (no real business).
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import random
W,H=760,1120; im=Image.new('RGB',(W,H),(248,246,238)); d=ImageDraw.Draw(im)
F=lambda s: ImageFont.truetype('/System/Library/Fonts/Menlo.ttc', s)
def c(y,t,s=30): w=d.textlength(t,font=F(s)); d.text(((W-w)/2,y),t,font=F(s),fill=(30,30,30))
def row(y,a,b='',cc='',e='',s=28):
    d.text((40,y),a,font=F(s),fill=(30,30,30))
    if b: d.text((390,y),b,font=F(s),fill=(30,30,30))
    if cc: d.text((450,y),cc,font=F(s),fill=(30,30,30))
    if e: d.text((W-40-d.textlength(e,font=F(s)),y),e,font=F(s),fill=(30,30,30))
c(40,'SAATHI MOMO PASAL',36); c(95,'Jhamsikhel, Lalitpur',26); c(135,'Table bill',26)
row(200,'Bill No: 2214',e='Date: 2083/09/11',s=24); row(240,'Table: 7',e='Pax: 4',s=24)
d.line((40,285,W-40,285),fill=(60,60,60),width=2)
row(300,'Particulars','Qty','Rate','Amount',26)
items=[('Buff Momo','2','220','440.00'),('Jhol Momo','2','250','500.00'),('Chicken Sekuwa','1','450','450.00'),('Lemon Soda','4','120','480.00'),('Masala Tea','4','60','240.00')]
y=350
for it in items: row(y,*it); y+=42
d.line((40,y+5,W-40,y+5),fill=(60,60,60),width=2); y+=20
for a,e in [('Sub Total','2,110.00'),('Service Charge 10%','211.00'),('VAT 13%','301.73'),('Grand Total','2,622.73')]:
    row(y,a,e=e,s=28 if a!='Grand Total' else 32); y+=44
d.line((40,y+5,W-40,y+5),fill=(60,60,60),width=2)
c(y+40,'Dhanyabad! Feri aaunuhola',26)
im=im.rotate(1.2,expand=True,fillcolor=(120,110,100))
bg=Image.new('RGB',(im.width+80,im.height+80),(118,108,96)); bg.paste(im,(40,40))
bg=bg.filter(ImageFilter.GaussianBlur(0.6)); bg.save('cap/bill_photo.jpg',quality=92)
