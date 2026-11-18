# -*- coding: utf-8 -*-
import zipfile, os, shutil, sys
src = sys.argv[1]
outdir = sys.argv[2]
os.makedirs(outdir, exist_ok=True)
with zipfile.ZipFile(src) as z:
    for n in z.namelist():
        if n.startswith('word/media/'):
            dst = os.path.join(outdir, os.path.basename(n))
            with z.open(n) as f, open(dst, 'wb') as g:
                shutil.copyfileobj(f, g)
            print(os.path.basename(n), z.getinfo(n).file_size)
