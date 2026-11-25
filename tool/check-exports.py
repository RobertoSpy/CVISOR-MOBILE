from pathlib import Path
import csv, io, json
import subprocess
import pymupdf as fitz
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1] / 'verification/exports'
tiles, summary = [], []
required = {'long-report': ['ULTIMUL_RAND_120', 'Ștefan Țară'], 'personal-data': ['FINAL_BIO', 'FINAL_COLOANA_11'], 'contract': ['Anexa 1', 'Anexa 2', 'Semnătura'], 'certificate': ['Raport de activitate', '12345678-abcd'], 'cv': ['ACTIVITATE_VERIFICATA', 'Ștefan Țară'], 'organization': ['Eveniment educațional 70']}
required.update({'browser-cv': ['Workshop de leadership', 'Audit Student'], 'browser-personal-data': ['FINAL_BIO'], 'browser-organization': ['Eveniment 60'], 'browser-partner': ['Cafea, ceai'], 'browser-admin-rewards': ['Ștefan Café', 'Evoluție în timp']})
required['register'] = ['Registrul de evidență a voluntarilor', 'Voluntar 80']
sources = [(file, file.stem) for file in sorted(root.glob('*.pdf'))]
sources += [(file, 'browser-' + file.stem) for file in sorted((root.parents[1]/'tests/ui/test-results').rglob('*.pdf'))]
for file, label in sources:
    doc = fitz.open(file)
    text = ' '.join(' '.join(page.get_text().split()) for page in doc)
    for value in required.get(label, []):
        assert value in text, (file.name, 'missing', value)
    assert 'NU_EXPORTA_' not in text
    assert '\ufffd' not in text
    for index, page in enumerate(doc):
        for block in page.get_text('dict')['blocks']:
            for line in block.get('lines', []):
                for span in line['spans']:
                    x0, y0, x1, y1 = span['bbox']
                    assert x0 >= 30 and x1 <= page.rect.width - 30, (file.name, index, span)
                    assert y0 >= 25 and y1 <= page.rect.height - 15, (file.name, index, span)
        pix = page.get_pixmap(matrix=fitz.Matrix(.5,.5))
        im = Image.frombytes('RGB', [pix.width, pix.height], pix.samples)
        tile = Image.new('RGB',(310,450),'#dddddd')
        tile.paste(im,(5,20)); ImageDraw.Draw(tile).text((5,3), f'{label} p{index+1}', fill='black')
        tiles.append(tile)
        if index in [0, len(doc)-1]:
            page.get_pixmap(matrix=fitz.Matrix(1.3,1.3)).save(root/f'{label}-{index+1}.png')
    summary.append({'name':label,'pages':len(doc),'textCharacters':len(text),'bytes':file.stat().st_size})
    print(file.name, len(doc), len(text))
canvas = Image.new('RGB',(1240,450*((len(tiles)+3)//4)),'white')
assert set(required) <= {item['name'] for item in summary}, 'Missing expected export samples'
for i,im in enumerate(tiles): canvas.paste(im,((i%4)*310,(i//4)*450))
canvas.save(root/'contact-sheet.png')
qr = Image.open(root/'qr.png').convert('RGBA')
assert qr.getpixel((0,0)) == (255,255,255,255)
assert qr.getpixel((qr.width//2,0)) == (255,255,255,255)
subprocess.run(['node', str(root.parents[1]/'tool/check-qr.mjs')], check=True)
rows = list(csv.reader(io.StringIO((root/'sample.csv').read_text(encoding='utf-8-sig'))))
assert rows[1] == ['Ștefan, Țară','a"b\nlinie','-12']
(root/'inspection.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
