"""Check World/items.json and World/drops.json. No engine needed."""
import json
from pathlib import Path
import re

ROOT=Path(__file__).resolve().parents[2]
WORLD=ROOT/'unreal/World'
CREATURES={'thornling','wisp','mossback','old_stump'}
KINDS={'plain_goods','foe_goods','animal_special','living','seeds','geode'}


def problems(items,drops,design,hunt,farm,cooking,building,projects):
    ids,names={},set()
    for item in items['items']:
        key=item['id']
        if key in ids:yield f'{key}: id used twice'
        ids[key]=item
        if not re.fullmatch('[a-z][a-z0-9_]{2,47}',key):yield f'{key}: not a permanent id'
        if item['kind'] not in KINDS:yield f'{key}: unknown kind'
        for name in [item['name'],*item.get('old_names',[])]:
            if name in names:yield f'{name}: name used twice'
            names.add(name)
    current={item['name']:item for item in ids.values()}
    for row in design['items']:
        if row['status']!='in_game':continue
        mine=ids.get(row['id'])
        if not mine or (mine['name'],mine['kind'])!=(row['name'],row['kind']):
            yield f"{row['id']}: the loot bible and the game disagree"
    # Everything the other rule files hand out has to be on the list.
    used=[s[k] for s in hunt['species'] if s['shots'] for k in ('meat','plain','special')]
    for crop in farm['crops']:used+=[crop['name'],crop['name']+' seeds']
    used+=[b['fruit'] for b in cooking['berries']]+[i for r in cooking['recipes'] for i in r['ingredients']]
    used+=['Wild berries',"Bramble's pouch",'Geode']
    for name in sorted(set(used)-set(current)):yield f'{name}: not on the master list'
    tables={t['creature']:t for t in drops['tables']}
    if set(tables)!=CREATURES or len(drops['tables'])!=len(CREATURES):yield 'drops: one table for each creature'
    for who,table in tables.items():
        if not any(ids.get(g['item'],{}).get('kind')=='foe_goods' for g in table['always']):
            yield f'{who}: no signature drop every time'
        for row in table['always']+table['rolls']:
            if row['item'] not in ids:yield f"{who}: unknown item {row['item']}"
            if row['count']<1:yield f"{who}: empty drop"
        for row in table['rolls']:
            start=row['chance']+row.get('chance_per_level',0)
            if not 0<start<1:yield f"{who}: {row['item']} needs a chance"
            # A promise that comes sooner than the average is the real drop rate.
            elif row['sure_by']*start<.999:yield f"{who}: {row['item']} promises sooner than its odds"
            if ids.get(row['item'],{}).get('kind')=='plain_goods':yield f"{who}: {row['item']} is shared, so nobody can roll for it"
        page=table.get('pattern')
        if page:
            if not 0<page['chance']<=1 or page['sure_by']*page['chance']<.999:yield f'{who}: pattern odds'
            if ids.get(page['spare'],{}).get('kind') in (None,'plain_goods') or page['count']<1:yield f'{who}: pattern spare'
    # A found pattern needs a creature that can teach it, and the other way round.
    teachers={p['found'] for p in building['patterns'] if 'found' in p}
    if teachers!={who for who,t in tables.items() if 'pattern' in t}:yield 'building: found patterns and drops disagree'
    seen=set()
    dropped={r['item'] for t in tables.values() for r in t['always']+t['rolls']}
    for plan in projects['projects']:
        if plan['id'] in seen:yield f"{plan['id']}: project used twice"
        seen.add(plan['id'])
        for good in plan['goods']:
            if good['item'] not in dropped:yield f"{plan['id']}: nothing drops {good['item']}"
            if not 1<=good['at_once']<=good['count']:yield f"{plan['id']}: {good['item']} count"


if __name__=='__main__':
    load=lambda path:json.loads(path.read_text(encoding='utf-8'))
    found=list(problems(load(WORLD/'items.json'),load(WORLD/'drops.json'),load(ROOT/'docs/loot/loot.json'),
        load(WORLD/'hunt.json'),load(WORLD/'farm.json'),load(WORLD/'cooking.json'),load(WORLD/'building.json'),load(WORLD/'projects.json')))
    if found:raise SystemExit('\n'.join(found))
    print('PASS master item list, drop tables, found patterns and village projects')
