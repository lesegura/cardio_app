import sys,json,io,base64
from pathlib import Path
import pypdfium2 as pdf
import openpyxl as xl
from openpyxl.styles import Font,PatternFill
from openpyxl.utils import get_column_letter
root=Path(__file__).resolve().parent
def render(d):
    with pdf.PdfDocument(d['path'],password=d['password']) as doc:
        page=doc[int(d['page'])-1]
        b=io.BytesIO()
        page.render(scale=3).to_pil().save(b,'PNG')
        return dict(n=len(doc),img=base64.b64encode(b.getvalue()).decode())
def export(d):
    w=xl.Workbook()
    s=w.active
    s.title='Lecturas'
    s.append(d['names'])
    for r in d['rows']:
        s.append(r)
        s.cell(s.max_row,1).data_type='s'
        s.cell(s.max_row,1).number_format='@'
    a=w.create_sheet('Diccionario')
    a.append(['Variable','Campo','Opción / definición'])
    for row in d['dict']:a.append(row)
    for sheet in w:
        sheet.freeze_panes='B2'
        sheet.auto_filter.ref=sheet.dimensions
        for c in sheet[1]:
            c.font=Font(color='FFFFFF',bold=True)
            c.fill=PatternFill('solid',fgColor='115E59')
            sheet.column_dimensions[c.column_letter].width=([34,54,110][c.column-1] if sheet==a else max(18,len(c.value)+4))
    w.save(d['out'])
    return dict(ok=True)
if __name__=='__main__':
    try:
        d=json.loads(sys.stdin.buffer.readline())
        print(json.dumps(render(d) if 'path' in d else export(d)))
    except Exception:
        print('{"error":true}')

