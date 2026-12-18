import json, re
html8 = open('/home/claude/QSL_Fleet_Prototype_v8.html', encoding='utf-8').read()
i = html8.index('const DATA = ') + len('const DATA = ')
obj, _ = json.JSONDecoder().raw_decode(html8[i:])
tpl = open('/home/claude/fleet_template.html', encoding='utf-8').read()
assert tpl.count('__DATA__') == 1
out = tpl.replace('__DATA__', json.dumps(obj, ensure_ascii=False))
out = out.replace('Prototype v3 · workbook sample data', 'Prototype v44 · workbook and dummy sample data')
open('/home/claude/QSL_Fleet_Prototype_v44.html', 'w', encoding='utf-8').write(out)
print('v44 built')
