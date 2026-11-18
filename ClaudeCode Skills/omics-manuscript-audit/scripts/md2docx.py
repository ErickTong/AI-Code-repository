# -*- coding: utf-8 -*-
"""Minimal, dependency-free Markdown -> DOCX converter (stdlib only)."""
import sys, re, os, zipfile
from xml.sax.saxutils import escape

NS = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'

def r(text, bold=False, italic=False, mono=False, size=None, color=None):
    props = []
    fonts = 'w:ascii="Consolas" w:hAnsi="Consolas" w:eastAsia="等线"' if mono else \
            'w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="宋体"'
    props.append('<w:rFonts %s/>' % fonts)
    if bold: props.append('<w:b/>')
    if italic: props.append('<w:i/>')
    if size: props.append('<w:sz w:val="%d"/><w:szCs w:val="%d"/>' % (size*2, size*2))
    if color: props.append('<w:color w:val="%s"/>' % color)
    return '<w:r><w:rPr>%s</w:rPr><w:t xml:space="preserve">%s</w:t></w:r>' % (
        ''.join(props), escape(text))

INLINE = re.compile(r'(\*\*.+?\*\*|`[^`]+`)')
def runs(text, base_bold=False, mono=False, size=None, color=None):
    out = []
    for piece in INLINE.split(text):
        if not piece: continue
        if piece.startswith('**') and piece.endswith('**'):
            out.append(r(piece[2:-2], bold=True, mono=mono, size=size, color=color))
        elif piece.startswith('`') and piece.endswith('`'):
            out.append(r(piece[1:-1], mono=True, size=size or 9, color=color))
        else:
            out.append(r(piece, bold=base_bold, mono=mono, size=size, color=color))
    return ''.join(out)

def para(text='', style=None, align=None, space_before=0, space_after=100,
         indent=0, shade=None, mono=False, size=None, bold=False, color=None,
         keep_next=False, border_left=None):
    ppr = []
    if style: ppr.append('<w:pStyle w:val="%s"/>' % style)
    if keep_next: ppr.append('<w:keepNext/>')
    if shade: ppr.append('<w:shd w:val="clear" w:color="auto" w:fill="%s"/>' % shade)
    if border_left:
        ppr.append('<w:pBdr><w:left w:val="single" w:sz="18" w:space="8" w:color="%s"/></w:pBdr>' % border_left)
    ppr.append('<w:spacing w:before="%d" w:after="%d" w:line="300" w:lineRule="auto"/>' % (space_before, space_after))
    if indent: ppr.append('<w:ind w:left="%d"/>' % indent)
    if align: ppr.append('<w:jc w:val="%s"/>' % align)
    body = runs(text, base_bold=bold, mono=mono, size=size, color=color) if text else ''
    return '<w:p><w:pPr>%s</w:pPr>%s</w:p>' % (''.join(ppr), body)

def cell(text, width, header=False, align=None):
    shd = '<w:shd w:val="clear" w:color="auto" w:fill="%s"/>' % ('E8EEF5' if header else 'FFFFFF')
    p = para(text, align=align, space_after=20, space_before=20,
             bold=header, size=9)
    # inject shading into the cell properties, not paragraph
    return ('<w:tc><w:tcPr><w:tcW w:w="%d" w:type="dxa"/>%s</w:tcPr>%s</w:tc>'
            % (width, shd, p))

def table(rows, ncols):
    total = 9000
    w = total // ncols
    borders = ('<w:tblBorders>' + ''.join(
        '<w:%s w:val="single" w:sz="4" w:space="0" w:color="B8C2CC"/>' % e
        for e in ['top','left','bottom','right','insideH','insideV']) + '</w:tblBorders>')
    out = ['<w:tbl><w:tblPr><w:tblW w:w="%d" w:type="dxa"/>%s'
           '<w:tblLayout w:type="fixed"/></w:tblPr>' % (total, borders)]
    out.append('<w:tblGrid>' + ''.join('<w:gridCol w:w="%d"/>' % w for _ in range(ncols)) + '</w:tblGrid>')
    for i, row in enumerate(rows):
        cells = ''.join(cell(c, w, header=(i == 0)) for c in row)
        trpr = '<w:trPr><w:tblHeader/></w:trPr>' if i == 0 else ''
        out.append('<w:tr>%s%s</w:tr>' % (trpr, cells))
    out.append('</w:tbl>')
    return ''.join(out)

def convert(md):
    lines = md.split('\n')
    body = []
    i = 0
    in_code = False
    code_buf = []
    while i < len(lines):
        ln = lines[i]
        s = ln.strip()

        if s.startswith('```'):
            if not in_code:
                in_code = True; code_buf = []
            else:
                in_code = False
                for c in code_buf:
                    body.append(para(c, mono=True, size=8, shade='F4F6F8',
                                     space_after=0, space_before=0, indent=120))
                body.append(para('', space_after=80))
            i += 1; continue
        if in_code:
            code_buf.append(ln); i += 1; continue

        if not s:
            i += 1; continue

        if s.startswith('---') and set(s) <= set('-'):
            body.append('<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" '
                        'w:color="C8D0D8"/></w:pBdr><w:spacing w:after="120"/></w:pPr></w:p>')
            i += 1; continue

        # tables
        if s.startswith('|') and i+1 < len(lines) and re.match(r'^\s*\|[\s:\-|]+\|\s*$', lines[i+1]):
            rows = []
            hdr = [c.strip() for c in s.strip('|').split('|')]
            ncols = len(hdr)
            rows.append(hdr)
            i += 2
            while i < len(lines) and lines[i].strip().startswith('|'):
                cells = [c.strip() for c in lines[i].strip().strip('|').split('|')]
                cells += [''] * (ncols - len(cells))
                rows.append(cells[:ncols])
                i += 1
            body.append(table(rows, ncols))
            body.append(para('', space_after=60))
            continue

        # headings
        m = re.match(r'^(#{1,4})\s+(.*)$', s)
        if m:
            lvl = len(m.group(1)); txt = m.group(2)
            sizes = {1: 18, 2: 14, 3: 12, 4: 11}
            body.append(para(txt, style='Heading%d' % min(lvl, 3),
                             space_before=(280 if lvl <= 2 else 180),
                             space_after=100, bold=True, size=sizes[lvl],
                             color='1F3864' if lvl <= 2 else '2E4A6B',
                             keep_next=True))
            i += 1; continue

        # blockquote
        if s.startswith('>'):
            txt = s.lstrip('>').strip()
            body.append(para(txt, shade='F2F6FA', border_left='5B8DB8',
                             indent=200, space_before=60, space_after=100, size=10))
            i += 1; continue

        # bullet / numbered list
        m = re.match(r'^([-•*]|\d+\.)\s+(.*)$', s)
        if m:
            marker = '• ' if m.group(1) in ('-','*','•') else m.group(1) + ' '
            body.append(para(marker + m.group(2), indent=340, space_after=50, size=10))
            i += 1; continue

        # normal paragraph
        body.append(para(s, space_after=90, size=10))
        i += 1
    return ''.join(body)

def build(md_path, docx_path):
    with open(md_path, encoding='utf-8') as f:
        md = f.read()
    content = convert(md)

    styles = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:docDefaults><w:rPrDefault><w:rPr>
<w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="宋体" w:cs="Times New Roman"/>
<w:sz w:val="20"/><w:szCs w:val="20"/></w:rPr></w:rPrDefault></w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/>
<w:pPr><w:outlineLvl w:val="0"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/>
<w:pPr><w:outlineLvl w:val="1"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Heading3"><w:name w:val="heading 3"/><w:basedOn w:val="Normal"/>
<w:pPr><w:outlineLvl w:val="2"/></w:pPr></w:style>
</w:styles>'''

    document = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:document xmlns:w="%s"><w:body>%s'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" '
        'w:header="709" w:footer="709" w:gutter="0"/></w:sectPr>'
        '</w:body></w:document>' % (NS, content))

    ct = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
</Types>'''

    rels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>'''

    drels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>'''

    with zipfile.ZipFile(docx_path, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('[Content_Types].xml', ct)
        z.writestr('_rels/.rels', rels)
        z.writestr('word/document.xml', document)
        z.writestr('word/styles.xml', styles)
        z.writestr('word/_rels/document.xml.rels', drels)
    print('WROTE', docx_path, os.path.getsize(docx_path), 'bytes')

if __name__ == '__main__':
    build(sys.argv[1], sys.argv[2])
