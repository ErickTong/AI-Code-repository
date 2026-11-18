# -*- coding: utf-8 -*-
"""Read-only extraction of docx text (paragraphs, tables, images, headers) via stdlib."""
import sys, os, zipfile, re
from xml.etree import ElementTree as ET

W = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
R = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}'

def para_text(p):
    parts = []
    for node in p.iter():
        tag = node.tag
        if tag == W + 't':
            parts.append(node.text or '')
        elif tag == W + 'tab':
            parts.append('\t')
        elif tag == W + 'br':
            parts.append('\n')
        elif tag == W + 'drawing' or tag == W + 'pict':
            parts.append('[IMAGE]')
    return ''.join(parts)

def para_style(p):
    pPr = p.find(W + 'pPr')
    if pPr is None:
        return ''
    st = pPr.find(W + 'pStyle')
    if st is not None:
        return st.get(W + 'val') or ''
    return ''

def walk_body(body, out, depth=0):
    for child in body:
        if child.tag == W + 'p':
            t = para_text(child).strip()
            st = para_style(child)
            if t:
                prefix = ''
                if st:
                    prefix = '[%s] ' % st
                out.append('  ' * depth + prefix + t)
        elif child.tag == W + 'tbl':
            out.append('  ' * depth + '<<<TABLE>>>')
            for tr in child.findall(W + 'tr'):
                cells = []
                for tc in tr.findall(W + 'tc'):
                    ct = []
                    for p in tc.findall(W + 'p'):
                        tt = para_text(p).strip()
                        if tt:
                            ct.append(tt)
                    cells.append(' / '.join(ct))
                out.append('  ' * depth + ' | '.join(cells))
            out.append('  ' * depth + '<<<END TABLE>>>')

def extract(path):
    out = []
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        out.append('=== FILE: %s ===' % os.path.basename(path))
        # document
        root = ET.fromstring(z.read('word/document.xml'))
        body = root.find(W + 'body')
        walk_body(body, out)
        # footnotes / endnotes / comments
        for extra, label in [('word/footnotes.xml', 'FOOTNOTES'),
                             ('word/endnotes.xml', 'ENDNOTES'),
                             ('word/comments.xml', 'COMMENTS')]:
            if extra in names:
                try:
                    er = ET.fromstring(z.read(extra))
                    txts = [para_text(p).strip() for p in er.iter(W + 'p')]
                    txts = [t for t in txts if t]
                    if txts:
                        out.append('=== %s ===' % label)
                        out.extend(txts)
                except Exception:
                    pass
        # headers/footers
        for n in names:
            if re.match(r'word/(header|footer)\d+\.xml', n):
                try:
                    hr = ET.fromstring(z.read(n))
                    txts = [para_text(p).strip() for p in hr.iter(W + 'p')]
                    txts = [t for t in txts if t]
                    if txts:
                        out.append('=== %s ===' % n)
                        out.extend(txts)
                except Exception:
                    pass
        # media list
        media = [n for n in names if n.startswith('word/media/')]
        out.append('=== MEDIA (%d) ===' % len(media))
        for m in media:
            out.append(m + '  ' + str(z.getinfo(m).file_size) + ' bytes')
    return '\n'.join(out)

if __name__ == '__main__':
    src = sys.argv[1]
    dst = sys.argv[2]
    result = extract(src)
    with open(dst, 'w', encoding='utf-8') as f:
        f.write(result)
    print('OK %d chars' % len(result))
