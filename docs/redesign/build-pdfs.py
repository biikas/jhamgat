from pathlib import Path
import json,io,math
from PIL import Image,ImageDraw,ImageFont
from reportlab.pdfgen import canvas
from reportlab.lib.pagesizes import A4
from reportlab.lib.colors import HexColor,white
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import Paragraph
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import ImageReader
from pypdf import PdfReader,PdfWriter
from fontTools.ttLib import TTFont as Font
from fontTools.varLib.instancer import instantiateVariableFont
ROOT=Path(__file__).resolve().parent;TMP=ROOT.parent.parent/'tmp/pdfs';OUT=ROOT.parent.parent/'output/pdf';OUT.mkdir(parents=True,exist_ok=True)
for name,weight in [('Body',450),('Bold',800)]:
 f=Font(ROOT/'assets/manrope.ttf');instantiateVariableFont(f,{'wght':weight},inplace=True);f.save(TMP/(name+'.ttf'));pdfmetrics.registerFont(TTFont(name,str(TMP/(name+'.ttf'))))
W,H=A4;INK=HexColor('#182B2C');TEAL=HexColor('#087F73');MUTED=HexColor('#5C6D6D');LINE=HexColor('#E2E8E6');LIME=HexColor('#D9F279')
def text(c,t,x,y,size=11,bold=False,color=INK):c.setFillColor(color);c.setFont('Bold' if bold else 'Body',size);c.drawString(x,y,t)
def para(c,t,x,y,width,size=11,leading=17,bold=False,color=INK):
 p=Paragraph(t,ParagraphStyle('p',fontName='Bold' if bold else 'Body',fontSize=size,leading=leading,textColor=color,spaceAfter=0));_,h=p.wrap(width,1000);p.drawOn(c,x,y-h);return y-h

def foot(c,n):c.setStrokeColor(LINE);c.line(42,43,W-42,43);text(c,'JHAMGAT / DESIGN EDITION 04',42,27,8,color=MUTED);text(c,f'{n:03}',W-62,27,8,color=MUTED)
def heading(c,k,t,n):text(c,k.upper(),42,H-45,9,True,TEAL);y=para(c,t,42,H-76,W-84,26,31,True);foot(c,n);return y

def jpeg(path):
 im=Image.open(path).convert('RGB');buf=io.BytesIO();im.save(buf,format='JPEG',quality=94,subsampling=0);buf.seek(0);return ImageReader(buf),im.width,im.height

def cover(c,title,sub,body,n=1):
 c.setFillColor(white);c.rect(0,0,W,H,fill=1,stroke=0);text(c,'JHAMGAT',42,H-65,18,True,TEAL);text(c,'DESIGN EDITION 04 / DECEMBER 2026',42,H-96,9,True,MUTED)
 y=para(c,title,42,H-151,W-84,45,49,True);y=para(c,sub,42,y-23,W-100,17,25,False,TEAL);para(c,body,42,y-30,W-100,11,18,False,MUTED)
 for i,id in enumerate(['explore','community','money']):
  img,iw,ih=jpeg(ROOT/f'review/screens/{id}.png');wid=151;hei=wid*ih/iw;c.drawImage(img,42+i*174,91,wid,hei)
 foot(c,n)

pages=json.loads((ROOT/'review/atlas-catalog.json').read_text());catalog=json.loads((ROOT/'review/screen-catalog.json').read_text());first={}
for i,p in enumerate(pages):first.setdefault(p['id'],i+3)
atlas=TMP/'atlas.pdf';c=canvas.Canvas(str(atlas),pagesize=A4);c.setTitle('Jhamgat - Complete UI mockups');c.setAuthor('Jhamgat design handoff')
cover(c,'The complete<br/>screen collection.','68 mobile routes. One connected journey.','Every screen, with continuation views for content below the fold, plus recovery states and desktop admin controls. Local sample data. No live transactions.');c.showPage()
heading(c,'Screen index','Find your next step.',2)
for i,s in enumerate(catalog):
 half=math.ceil(len(catalog)/2);col=0 if i<half else 1;r=i if i<half else i-half;x=42+col*263;y=H-142-r*19
 text(c,f'{first[s["id"]]:03}',x,y,9,True,TEAL);text(c,s['name'],x+28,y,8.5,True);text(c,s['group'],x+28,y-10,6.5,color=MUTED)
c.showPage()
for i,p in enumerate(pages):
 n=i+3;heading(c,p['group'],p['name'],n)
 img,iw,ih=jpeg(ROOT/'review'/p['file']);wid=292;hei=wid*ih/iw;c.drawImage(img,42,85,wid,hei)
 y=H-155;text(c,f'VIEW {p["part"]} OF {p["parts"]}',360,y,8,True,TEAL);y-=22
 y=para(c,p['heading'],360,y,W-402,18,23,True);y=para(c,p['description'],360,y-18,W-402,10.5,17,False,MUTED)
 y-=24;c.setStrokeColor(LINE);c.line(360,y,W-42,y);y-=23;text(c,'DESIGN NOTES',360,y,8,True,TEAL);y-=16
 for j,note in enumerate(p['notes']):y=para(c,f'<b>{j+1:02}</b>  {note}',360,y,W-402,10,16,False,MUTED)-16
 if p['parts']>1:para(c,'The next view continues the same scrollable screen. Repeated content preserves context.' if p['part']<p['parts'] else 'Final continuation view. The header and action bar stay in place while the content scrolls.',360,min(y-15,235),W-402,9,15,False,MUTED)
 text(c,'Prototype / '+p['id'],42,64,8,color=MUTED);c.showPage()
admin=[('allowances','Explore allowances','Configure free answers, reset periods and the Plus allowance. The store owns the actual billing price.'),('overrides','Individual account allowances','Set a free-account override with an expiry and reason. Preserve used answers, and audit changes.'),('reviews','Review timing','Experience-based eligibility with a cooldown. No sentiment screening or incentive controls.'),('cost','Service guardrails','Pause AI separately from personal limits. Budget, tool and timeout fields require production server enforcement.'),('audit','Change history','A reason and value diff make configuration changes reviewable. This history is local demonstration data.'),('preview','Offer preview','See the customer-facing result before publishing. A free continuation remains available.')]
for j,(id,title,desc) in enumerate(admin):
 n=len(pages)+3+j;y=heading(c,'Desktop admin / local preview',title,n);y=para(c,desc,42,y-18,W-84,11,18,False,MUTED);img,iw,ih=jpeg(ROOT/f'review/admin-{id}.png');wid=min(W-84,355 if id=='preview' else W-84);hei=wid*ih/iw
 if hei>y-90:hei=y-90;wid=hei*iw/ih
 c.drawImage(img,(W-wid)/2,y-hei-25,wid,hei);c.showPage()
c.save()
def corrected_index(offset):
 b=io.BytesIO();cv=canvas.Canvas(b,pagesize=A4);cv.setFillColor(white);cv.rect(0,0,W,H,fill=1,stroke=0);heading(cv,'Screen index','Find your next step.',offset+2)
 for i,item in enumerate(catalog):
  half=math.ceil(len(catalog)/2);col=0 if i<half else 1;r=i if i<half else i-half;x=42+col*263;y=H-142-r*19
  text(cv,f'{first[item["id"]]+offset:03}',x,y,9,True,TEAL);text(cv,item['name'],x+28,y,8.5,True);text(cv,item['group'],x+28,y-10,6.5,color=MUTED)
 cv.save();b.seek(0);return PdfReader(b).pages[0]
def number_pages(writer,label):
 for i,pg in enumerate(writer.pages):
  b=io.BytesIO();ov=canvas.Canvas(b,pagesize=A4);ov.setFillColor(white);ov.rect(0,0,W,39,fill=1,stroke=0);text(ov,label,42,23,7.5,color=MUTED);text(ov,f'{i+1:03} / {len(writer.pages):03}',W-93,23,7.5,color=MUTED);ov.save();b.seek(0);pg.merge_page(PdfReader(b).pages[0])

# Standalone concise visual book combines visual board and the full screen atlas.
ui=PdfWriter();ui.append(str(TMP/'visual.pdf'),outline_item='Visual direction');off=len(ui.pages);ui.append(str(atlas),outline_item='Mobile screens and admin controls')
for s in catalog:ui.add_outline_item(s['name'],off+first[s['id']]-1)
ui.pages[off+1].merge_page(corrected_index(off));number_pages(ui,'JHAMGAT / UI MOCKUPS / DESIGN EDITION 04')
ui.add_metadata({'/Title':'Jhamgat - UI mockups and visual direction','/Author':'Jhamgat design handoff'});ui.write(str(OUT/'Jhamgat-UI-Mockups.pdf'))
# Master book has one cover and one exact contents page, then all original and new work.
sections=[('Design edition 04: UI, Explore, subscriptions, reviews and admin','edition.pdf'),('Approved product journey, launch and revenue strategy','strategy.pdf'),('Visual direction and component language','visual.pdf'),('Complete mobile screen collection and admin mockups','atlas.pdf'),('Implementation audit and source references','implementation.pdf'),('Market, distribution and revenue research','market.pdf'),('Platform, data, billing and trust research','platform.pdf')]
counts=[len(PdfReader(str(TMP/f)).pages) for _,f in sections];starts=[];n=3
for ct in counts:starts.append(n);n+=ct
front=TMP/'front.pdf';c=canvas.Canvas(str(front),pagesize=A4);cover(c,'Your next<br/>jhamgat, sorted.','The complete product & design handoff.','A contemporary app direction, the full journey, every mockup, configurable AI limits, subscription and review flows, implementation priorities, market strategy and revenue experiments.');c.showPage();heading(c,'Complete handoff','Inside this edition.',2);y=H-150
for i,((title,_),start,ct) in enumerate(zip(sections,starts,counts)):
 text(c,f'{i+1:02}',42,y,13,True,TEAL);end=para(c,title,80,y+3,W-170,15,21,True);text(c,str(start),W-67,y,13,True,TEAL);y=end-12;para(c,f'{ct} pages',80,y,W-160,9,14,False,MUTED);y-=41
para(c,'Read the design edition first. The screen collection includes continuation views so the PDF retains content below the fold. Research notes document what was checked and what remains unverified.',42,135,W-84,10,16,False,MUTED);c.showPage();c.save()
master=PdfWriter();master.append(str(front));
for (title,f),start in zip(sections,starts):master.append(str(TMP/f),outline_item=title)
master.pages[starts[3]].merge_page(corrected_index(starts[3]-1));number_pages(master,'JHAMGAT / COMPLETE HANDOFF / DESIGN EDITION 04')
master.add_metadata({'/Title':'Jhamgat - Complete product and design handoff','/Author':'Jhamgat design handoff','/Subject':'UI mockups, journeys, Explore Plus, admin controls, launch strategy and implementation research'});master.write(str(OUT/'Jhamgat-Complete-Handoff.pdf'))
summary={'masterPages':len(master.pages),'uiPages':len(ui.pages),'sections':[{'title':s[0],'page':start,'pages':ct} for s,start,ct in zip(sections,starts,counts)],'mobileRoutes':len(catalog),'mobileAndRecoveryViews':len(pages)};(TMP/'build-summary.json').write_text(json.dumps(summary,indent=2));print(json.dumps(summary,indent=2))
# Make a fresh shareable visual preview from final screen images.
canvas_im=Image.new('RGB',(1680,1080),'#f4f7f6');d=ImageDraw.Draw(canvas_im);f1=ImageFont.truetype(str(TMP/'Bold.ttf'),60);f2=ImageFont.truetype(str(TMP/'Body.ttf'),22);d.text((55,35),'Good plans. Better company.',font=f1,fill='#182b2c');d.text((58,118),'JHAMGAT / DESIGN EDITION 04   ·   Explore, gather, settle, repeat.',font=f2,fill='#087f73')
for i,id in enumerate(['explore','explore-chat','money','plus']):
 im=Image.open(ROOT/f'review/screens/{id}.png').convert('RGB');im.thumbnail((360,780));canvas_im.paste(im,(55+i*405,205));d.text((55+i*405,1010),{'explore':'01  Explore','explore-chat':'02  AI chat','money':'03  Money','plus':'04  Explore Plus'}[id],font=f2,fill='#526d61')
canvas_im.save(ROOT/'jhamgat-preview.png')
