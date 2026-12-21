"""Static checks only. Does not substitute for a Discourse build or RSpec."""
import pathlib, re, subprocess, tempfile, sys, zipfile
root = pathlib.Path(__file__).resolve().parents[1]
base = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None
count = templates = 0
for path in (root/'assets/javascripts').rglob('*'):
    if path.suffix not in ('.js','.gjs'): continue
    source = path.read_text()
    for t in re.findall(r'<template>(.*?)</template>',source,re.S):
        assert not re.search(r'{{#(?:if|unless)\b[^}]*\bincludeZero\s*=',t), f'{path}: legacy includeZero is not supported by Ember 7.3'
        stack = []
        for match in re.finditer(r'{{([#/])([\w-]+)\b',t):
            direction,name=match.groups()
            if direction=='#': stack.append(name)
            else: assert stack and stack.pop()==name, f'{path}: mismatched {name}'
        assert not stack, f'{path}: open blocks {stack}'
        templates += 1
    source=re.sub(r'<template>.*?</template>','',source,flags=re.S)
    source=re.sub(r'@(tracked|action)\s+','',source)
    with tempfile.NamedTemporaryFile(suffix='.mjs',mode='w') as f:
        f.write(source); f.flush()
        subprocess.run(['node','--check',f.name],check=True,capture_output=True)
    count+=1
print(f'PASS: {count} JavaScript files (templates/decorators stripped); {templates} template block checks.')
if base:
    with zipfile.ZipFile(base) as z:
        old=[n for n in z.namelist() if re.search(r'/db/migrate/.*\.rb$',n)]
        for n in old:
            rel=n.split('/db/migrate/',1)[1]
            assert (root/'db/migrate'/rel).read_bytes()==z.read(n),rel
        print(f'PASS: {len(old)} old migrations byte-for-byte unchanged.')
for folder in ['app','assets','db','config']:
    for path in (root/folder).rglob('*'):
        if path.is_file():
            assert not re.search(r'sorae_(?:tournament_)?payments|/payment\.json|payment_totals',path.read_text()),path
print('PASS: no payment tables/routes/totals found.')
