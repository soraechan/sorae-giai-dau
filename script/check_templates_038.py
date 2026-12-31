"""Conservative structure checks; actual Ember compilation remains required."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]
components=root/'assets/javascripts/discourse/components'
names=['sorae-live-board','sorae-gifts','sorae-giai-dau-board','sorae-rank-table','sorae-prize-photo','sorae-tournament-media','sorae-competition-entries']
void={'area','base','br','col','embed','hr','img','input','link','meta','param','source','track','wbr'}
# Recognize mustaches as one token even within attribute values.
must=r'\{\{[\s\S]*?\}\}'
tag=r'</?[A-Za-z][\w.:-]*(?:'+must+r'|"[^"]*"|\'[^\']*\'|[^>"\'\{]|\{(?!\{))*?>'
tokens=re.compile(must+'|'+tag)
for name in names:
    source=(components/(name+'.gjs')).read_text()
    tpl=source.split('<template>',1)[1].rsplit('</template>',1)[0]
    html=[]; blocks=[]
    for m in tokens.finditer(tpl):
        token=m.group()
        line=tpl[:m.start()].count('\n')+1
        at=f'{name}:template line {line}'
        if token.startswith('{{'):
            if token.startswith('{{#'):
                block=re.match(r'{{#([\w-]+)',token).group(1)
                params=re.search(r'\bas\s+\|([^|]*)\|',token)
                blocks.append((block,html[:],set(params.group(1).split()) if params else set()))
            elif token.startswith('{{else') or token.startswith('{{/'):
                assert blocks,(at,token)
                block,expected,params=blocks[-1]
                assert html==expected,(at,token,html,expected)
                if token.startswith('{{/'):
                    assert token[3:-2].strip()==block,(at,token,block)
                    blocks.pop()
            continue
        name_tag=re.match(r'</?([\w.:-]+)',token).group(1)
        if token.startswith('</'):
            assert html and html[-1]==name_tag,(at,token,html[-4:])
            html.pop()
        else:
            active=set().union(*(b[2] for b in blocks))
            assert name_tag not in active,(at,'local shadows tag',name_tag)
            if name_tag not in void and not token.endswith('/>'):html.append(name_tag)
    assert not html and not blocks,(name,html,blocks)
    print('PASS template branches/tags/scope:',name)
