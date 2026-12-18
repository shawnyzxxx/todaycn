import json
d = json.load(open('mechanics.json', encoding='utf-8'))
v = d['values']
print('VALUES', len(v))
print('VERIFIED', sum(1 for x in v if x.get('verified') is True))
print('ESTIMATED', sum(1 for x in v if x.get('estimated') is True))
