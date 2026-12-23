"""Check all story pages before opening a camp. No engine or private art needed."""
import argparse
from copy import deepcopy
import json
from pathlib import Path
import re
import math

STORY = Path(__file__).resolve().parents[1]/'World/story'
KINDS = set('go talk gather deliver use do make together study defeat choose place'.split())


def require(condition, why):
    if not condition:
        raise ValueError(why)


def identifier(value):
    return isinstance(value, str) and re.fullmatch('[a-z][a-z_0-9]*', value)


STAGES = ['staked','framed','roofed','finished']
SPEAKERS = {'Bramble','Clem','Mayor Hale','Tobin','Wren','Hazel','Mags','Ezgi','The Balloonist','Ambrose'}
HOMES = ('band_house','cottage','forge','kitchen','hazel_home','mags_home','wren_home','town_hall')
ROOFS = {'gable','double','loft','crooked'}


def words(s):
    return isinstance(s,str) and s.strip() and len(s)<=192


def colour(s):
    return isinstance(s,str) and re.fullmatch('[0-9a-fA-F]{6}',s)


def village(plan):
    lots = {}
    require(plan['format']==1 and 0<=plan['door_clearance_cm']<=500, 'village format')
    require(plan.get('tutorial_days')==11, 'finish day eleven to host or visit')
    require(0<plan['stockpile']['radius_cm']<=500 and len(plan['stockpile']['at_cm'])==3, 'stockpile')
    post = plan['post']
    require(0<post['solo_cm_s']<post['pair_cm_s'] and post['grip_cm']>0, 'post speeds')
    edge = plan['forest_edge']
    x,y,z = edge['at_cm']
    require(abs(x)<=2200 and 2600<=y<2900 and z==0 and 250<=edge['radius_cm']<=350, 'forest edge')
    require(plan['keep_clear_cm']>0 and plan['stake_spacing_cm']>0, 'home clearance')
    require(plan['mayor']['walk_cm_s']>0 and 0<plan['mayor']['lean_degrees']<=45, 'mayor')
    require(len({p['step'] for p in plan['lamps']})==len(plan['lamps'])==4, 'road posts')
    d=plan['district']
    cx,cy,z=d['at_cm']
    depth,width=d['half_depth_cm'],d['half_width_cm']
    require(z==0 and 600<=depth and 600<=width and 200<=d['road_width_cm']<=600, 'street size')
    require(-20000<=d['west_edge_cm']<=cx-depth-300 and abs(cy)+width<=2790,'street outside map')
    require(13<(-cx-depth-200)/380<17,'lane should take about 15 seconds')
    def inside(x,y,z=0):
        return abs(x-cx)<=depth and abs(y-cy)<=width
    require(all(inside(*plan[k]['at_cm']) for k in ('stockpile','wagon','board')), 'public site outside village')
    require(math.hypot(*plan['fire_basket']['at_cm'])<plan['keep_clear_cm'], 'sharing basket stays at fire')
    for row in plan['lots']:
        key = row['id']
        require(identifier(key) and key not in lots and row['name'], 'lot ID')
        require(row['kind'] in ('house','ruin') and type(row['bundle']) is int and 1<=row['bundle']<=10, key)
        require(len(row['at_cm'])==3 and all(abs(n)<100000 for n in row['at_cm']), key)
        require(-360<=row['facing']<=360 and len(row['footprint_cm'])==2 and
                all(200<=n<=3000 for n in row['footprint_cm']), key)
        x,y,_=row['at_cm']
        a=math.radians(row['facing'])
        ca,sa=math.cos(a),math.sin(a)
        l,w=(v*.5 for v in row['footprint_cm'])
        require(all(inside(x+i*ca-j*sa,y+i*sa+j*ca)
                    for i,j in [(i,j) for i in (-l,l) for j in (-w,w)]+[(l+plan['door_clearance_cm'],0)]),
                'entire building and door must fit in village '+key)
        if row['kind']=='ruin':
            require(row['repair_units']==4*row['bundle'], 'four repairs at '+key)
        if key in HOMES:
            looks=row.get('looks',[])
            require(len({p['id'] for p in looks})==len({p['picture'] for p in looks})==len(looks)==3
                    and all(identifier(p['id']) and words(p['label']) and p['picture'] in ROOFS
                            and all(colour(p[c]) for c in ('wall','roof','trim')) for p in looks), 'three looks at '+key)
        lots[key] = row
    require(lots, 'no village lots')
    return lots


def validate(data, filename, keys, lots=None):
    day = data['day']
    require(data['format'] == 1 and type(day) is int and 1 <= day <= 99 and filename==f'day-{day:02}.json', 'day number')
    require(0 < data['fade_seconds'] <= 30, 'fade length')
    for key in ('hint', 'entrance', 'night'):
        require(isinstance(data[key],str) and data[key].strip(), key)
    posted = {}
    staff = 0
    for job in data.get('lots',[]):
        key = job['id']
        require(key in lots and key not in posted and job['stage'] in STAGES, 'invalid lot '+key)
        posted[key] = STAGES.index(job['stage'])
        if 'builder' in job:
            staff += 1
            require(identifier(job['builder']) and staff<=1, 'builder assignment')
        if lots[key]['kind']=='ruin':
            require(not posted[key] and 'overnight' not in job, 'ruins start at the foundations')
    repairs = {}
    places = data['targets']
    for key, place in places.items():
        require(identifier(key), key)
        if 'border' in place:
            require(place=={'border':True}, 'ambiguous border')
            continue
        if 'lot' in place:
            require('at_cm' not in place and 'area' not in place and place['lot'] in posted, 'invalid lot target '+key)
        else:
            require(len(place['at_cm'])==3 and all(isinstance(x,(int,float)) and abs(x)<100000 for x in place['at_cm']), key)
            if 'area' in place:
                require(place['area']=='whisperwood' and max(map(abs,place['at_cm']))<6000, 'invalid forest target '+key)
        require(0 < place['radius_cm'] <= 3000, key)
    require(data['bed'] in places, 'no bed')
    missions = data['missions']
    require(missions and [i for i,m in enumerate(missions) if m.get('last')] == [len(missions)-1],
            'mark the last mission once, at the end')
    kinds = set()
    each = False
    practice=data.get('test_only')
    for number,mission in enumerate(missions):
        mid = mission['id']
        require(identifier(mid) and mid not in keys, f'duplicate or invalid mission {mid}')
        keys.add(mid)
        require(mission['name'] and words(mission.get('giver')) and mission['opens'] and mission['steps'], mid+' giver')
        if not practice:
            require(mission['giver'] in SPEAKERS,mid+' giver')
            require(words(mission.get('why')),mid+' why')
            brief=mission.get('brief',[])
            require(2<=len(brief)<=4 and brief[0].get('speaker')==mission['giver'],mid+' brief')
            for sentence in brief+mission.get('done',[]):
                require(sentence.get('speaker') in SPEAKERS and words(sentence.get('line')),mid+' dialogue')
            for field in ('scene','finale'):
                validate_scene(mission,field,lots or {},day)
            if 'stand' in mission:
                # Nobody runs across the village just to be told what to do there.
                close=[mission['steps'][0]]+([missions[number-1]['steps'][-1]] if number else [])
                require(spot(mission['stand']) and min(math.dist(mission['stand'][:2],
                        middle(places[s['target']],lots or {})) for s in close)<1000, mid+' stand near a job')
            last=all(later.get('giver')!=mission['giver'] for later in missions[number+1:])
            card=mission.get('job_card')
            require(last==bool(card),mid+' job_card')
            if last:
                require(words(card.get('title')) and words(card.get('closing')) and
                        2<=len(card.get('lines',[]))<=4 and all(map(words,card['lines'])),mid+' job_card')
        for step in mission['steps']:
            key, kind = step['id'],step['type']
            require(identifier(key) and key not in keys, f'duplicate or invalid step {key}')
            keys.add(key)
            require(kind in KINDS, f'unknown step {kind}')
            kinds.add(kind)
            require(step.get('target') in places, f'missing target for {key}')
            require(step['scope'] in ('each','shared') and step['text'], key)
            if 'teach' in step:
                require(isinstance(step['teach'],list) and 1<=len(step['teach'])<=2 and
                        all(map(words,step['teach'])),key+' teaching')
            require(practice or 'draft' not in step, key+' draft words')
            require('voice' not in step or step['voice'] in SPEAKERS and words(step.get('line')), key+' voice')
            require('confirm' not in step or kind=='choose' and words(step['confirm']), key+' confirm')
            each |= step['scope']=='each'
            for field,minimum in (('amount',1), ('per_player',0)):
                amount = step.get(field,minimum)
                require(type(amount) is int and minimum <= amount <= 10, f'{key} {field}')
            if kind in ('gather','deliver'):
                require(identifier(step['material']), key)
            lot = places[step['target']].get('lot')
            if 'stage' in step:
                require(lot and lots[lot]['kind']!='ruin' and step['stage'] in STAGES and
                        STAGES.index(step['stage'])==posted[lot]+1, 'stage order at '+key)
                posted[lot]+=1
            if lot and kind=='deliver':
                require(practice or not lots[lot].get('looks'), 'villagers build their own '+lot)
                require(step['scope']=='shared' and step['material'] in ('wood','stone'), key)
                if lots[lot]['kind']=='ruin':
                    require(not step.get('per_player') and step.get('amount',1)%lots[lot]['bundle']==0, key)
                    repairs[lot]=repairs.get(lot,0)+step.get('amount',1)
            if kind == 'together':
                require(step['scope']=='shared' and 0 < step['seconds'] <= 60, key)
            if kind == 'study':
                require(step['seconds']>0 and (not data.get('test_only') or step['quiet_cm_s']>0), key)
            if kind == 'choose':
                options=step['options']
                if practice:
                    require(2<=len(set(options))==len(options)<=4 and all(options),key)
                else:
                    require(step['scope']=='shared' and 2<=len({o['id'] for o in options})==len(options)<=(4 if lot else 8) and
                            all(identifier(o['id']) and words(o['label']) for o in options),key+' options')
                    if lot:
                        require(options==[{k:v[k] for k in ('id','label','picture')} for v in lots[lot]['looks']],
                                key+' building previews')
                    else:
                        require(all(colour(o.get('picture')) for o in options),key+' swatch')
                        require(all(words(o['detail']) for o in options if 'detail' in o),key+' detail')
            else:
                require('options' not in step, key)
    for job in data.get('lots',[]):
        if 'overnight' in job:
            require(job['overnight'] in STAGES and posted[job['id']]+1==STAGES.index(job['overnight']), 'overnight order')
    if not practice:
        opening=[m['scene'] for m in missions if 'scene' in m]
        name=ARRIVALS.get(day)
        require(len(opening)==int(name is not None), 'one introduction for each newcomer')
        require(not name or any(line.get('speaker')==name for line in opening[0]['lines']), 'introduce '+str(name))
    for lot,n in repairs.items():
        require(n==lots[lot]['repair_units'], 'incomplete repair '+lot)
    if data['day']==2:
        require(not each and [m['id'] for m in missions]==['music_home','first_nail','flags'] and
                [s['id'] for m in missions for s in m['steps']]==[
                    'band_post','cottage_look','steady_wall','pick_ribbon','flag_a','flag_b','flag_c','flag_d'],
                'Hale starts at the Band House, with no personal land claim')
    elif practice or day<7:
        require(each, 'one personal step per day')
    else:
        # Joining opens after the tutorial, so its later days are one camper's.
        require(not each, 'later lessons are solo')
        validate_later(data, posted)
    return kinds


LATER = {
    7: 'meet_ezgi stones_a stones_b stones_c pick_hazel hazel_gift pick_mags pick_wren',
    8: 'claws_a claws_b claws_c claws_report eat_well sharpen lucky_turnip fell_stump walk_home',
    9: 'try_garden try_pot try_anvil try_fire beams heave rope_a rope_b roof_ribbon bell_ore bell_air thumbprint take_oath',
    10: 'pick_hall heave_hall hang_records enter_fair meet_balloon sell_one string_a string_b string_c',
    11: 'meet_ambrose stove_look pick_object cast_first back_to_fire',
}


def validate_later(data, posted):
    """The step names that the game code gives special handling, and safe endings."""
    day = data['day']
    steps = [s for m in data['missions'] for s in m['steps']]
    require([s['id'] for s in steps]==LATER[day].split(), f'day {day} step order')
    wood = {k for k,p in data['targets'].items() if p.get('area')=='whisperwood'}
    for mission in data['missions']:
        require(mission['steps'][-1]['target'] not in wood, mission['id']+' ends by its teacher in the village')
    step = {s['id']:s for s in steps}
    if day==8:
        require(step['fell_stump']['type']=='defeat' and step['fell_stump'].get('amount',1)==1, 'one Old Stump')
    if day==9:
        require([o['id'] for o in step['take_oath']['options']]==
                'farmer builder hunter miner smith cook clothier'.split() and step['take_oath'].get('confirm'),
                'seven titles, asked twice')
    if day==11:
        require([o['id'] for o in step['pick_object']['options']]=='matchstick whistle seed candle'.split() and
                step['pick_object'].get('confirm'), 'four schools, asked twice')


PROPS = {'wagon','balloon','cart','tortoise','goat','owl'}
RIDERS = {'wagon':'Ezgi','balloon':'The Balloonist','cart':'Mags','tortoise':'Ambrose'}
ACTS = set('Talk Excited Listen Wave Point Laugh Shrug LookUp LookDown Greet StepDown Climb Hail Lean Set Soil Heave '
           'Crouch Eat Steal Lie Blink'.split())


def spot(p):
    return isinstance(p,list) and 2<=len(p)<=3 and all(isinstance(n,(int,float)) and abs(n)<20000 for n in p)


def middle(place,lots):
    return lots[place['lot']]['at_cm'][:2] if 'lot' in place else place['at_cm'][:2]


def validate_scene(mission, field, lots, day):
    """A newcomer's introduction, or the last evening of a job. Each beat is a
    spoken line, or a silent one carried by the camera and whoever is moving."""
    scene = mission.get(field)
    if scene is None:
        return
    mid = mission['id']+' '+field
    actors = SPEAKERS|PROPS
    require(set(scene)=={'view','at','lines'} and -360<=scene['view']<=360, mid+' shape')
    require(scene['at'] and set(scene['at'])<=actors and all(map(spot,scene['at'].values())), mid+' marks')
    beats = scene['lines']
    require(2<=len(beats)<=28, mid+' length')
    present = set(scene['at'])|{RIDERS[k] for k in scene['at'] if k in RIDERS}
    speakers = [b['speaker'] for b in beats if 'speaker' in b]
    require(field=='finale' or set(speakers)<=present|{k for b in beats for k in b.get('move',{})}, mid+' speaker without a mark')
    for number,beat in enumerate(beats,1):
        name = f'{mid} beat {number}'
        require(set(beat)<={'speaker','line','shot','seconds','cam','move','pace','act','face'}, name+' field')
        if 'line' in beat:
            require(beat.get('speaker') in SPEAKERS and words(beat['line']), name+' dialogue')
        else:
            require('speaker' not in beat and 'cam' in beat and beat.get('seconds',0)>0, name+' silent')
        seconds = beat.get('seconds',0)
        require(0<=seconds<=30, name+' seconds')
        # Everybody gets time to read what was said.
        require(not seconds or len(beat.get('line',''))/seconds<=20, name+' too quick to read')
        require(beat.get('shot','wide') in ('wide','tall','music'), name+' shot')
        moves = beat.get('move',{})
        require(set(moves)<=actors and all(1<=len(p)<=16 and all(map(spot,p)) for p in moves.values()), name+' move')
        present |= set(moves)
        require(set(beat.get('pace',{}))<=set(moves) and all(20<=v<=900 for v in beat.get('pace',{}).values()), name+' pace')
        require(set(beat.get('act',{}))<=present and set(beat.get('act',{}).values())<=ACTS, name+' act')
        require(set(beat.get('face',{}))<=present and all(map(spot,beat.get('face',{}).values())), name+' face')
        cam = beat.get('cam')
        if cam:
            require(set(cam)=={'eye','look','fov'} and 1<=len(cam['eye'])<=4 and
                    all(spot(p) and len(p)==3 and p[2]>=40 for p in cam['eye']) and 1<=len(cam['look'])<=2 and
                    all(p in present if isinstance(p,str) else spot(p) for p in cam['look']) and 20<=cam['fov']<=95, name+' camera')
        for row in lots.values():
            x,y,_ = row['at_cm']
            turn = math.radians(row['facing'])
            depth,width = (n*.5 for n in row['footprint_cm'])
            def within(p,margin):
                dx,dy = p[0]-x,p[1]-y
                return (abs(dx*math.cos(turn)+dy*math.sin(turn))<depth+margin and
                        abs(dy*math.cos(turn)-dx*math.sin(turn))<width+margin)
            if (row['id'].endswith('_home') and day<7) or (row['id']=='pavilion' and day<9):
                continue
            require(not any(within(p,25) for p in (cam or {}).get('eye',[])), name+' camera inside '+row['id'])
            require(row['id']=='forge' or not any(within(p,0) and not (row['id']=='pavilion' and len(p)==3 and p[2]==114)
                                             for w in moves.values() for p in w), name+' walks into '+row['id'])


# Everyone who walks into the village for the first time is introduced.
ARRIVALS = {3:'Tobin',4:'Wren',5:'Hazel',6:'Mags',7:'Ezgi',10:'The Balloonist',11:'Ambrose'}


def negative_scenes(data,lots):
    """Break one introduction in each way that would spoil the film."""
    def broken(change):
        bad = deepcopy(data)
        change(next(m['scene'] for m in bad['missions'] if 'scene' in m))
        try:
            validate(bad,f"day-{bad['day']:02}.json",set(),lots)
        except ValueError:
            return
        raise AssertionError('accepted a broken film')
    def first(scene,key):
        return next(b for b in scene['lines'] if key in b)
    broken(lambda s:s['lines'].append({'seconds':3}))
    broken(lambda s:first(s,'cam')['cam'].update(look=['Baxter']))
    broken(lambda s:first(s,'cam')['cam'].update(eye=[[-6970,-1400,150]]))
    broken(lambda s:first(s,'move')['move'].update(Nobody=[[0,0]]))
    broken(lambda s:first(s,'act')['act'].update({'Mayor Hale':'Juggle'}))
    broken(lambda s:first(s,'line').update(seconds=.5))
    broken(lambda s:s['lines'].extend(s['lines']*2))
    print('PASS seven broken films rejected: no camera, unknown subject, eye inside a wall, stranger, gesture, rush, length')


def negative_lessons(data,lots):
    for field in ('giver','why','brief','job_card','picture'):
        bad=deepcopy(data)
        if field=='picture':
            del bad['missions'][1]['steps'][0]['options'][0][field]
        else:
            del bad['missions'][-1 if field=='job_card' else 0][field]
        try:
            validate(bad,'day-02.json',set(),lots)
        except ValueError as exc:
            require((field if field!='picture' else 'previews') in str(exc),str(exc))
        else:
            raise AssertionError('missing '+field)
    print('PASS rejects absent giver, why, briefing, last card and picture')


def negative(data):
    for problem in ('type','target','last'):
        bad = deepcopy(data)
        if problem == 'last':
            del bad['missions'][-1]['last']
        else:
            bad['missions'][0]['steps'][0][problem]='unknown'
        try:
            validate(bad,'day-90.json',set())
        except ValueError as exc:
            require(problem in str(exc) or problem=='type' and 'unknown step' in str(exc), str(exc))
        else:
            raise AssertionError(problem)
    print('PASS rejects unknown step types, missing targets and a missing final mission')


def negative_lots(data, lots):
    for reason in ('target', 'stage', 'overnight', 'builder'):
        bad = deepcopy(data)
        step = bad['missions'][0]['steps'][0]
        if reason=='target':
            bad['targets'][step['target']]['lot']='missing'
        elif reason=='stage':
            step['stage']='finished'
        elif reason=='overnight':
            bad['lots'][0]['overnight']='finished'
        else:
            bad['lots'].append(dict(id='old_shed', builder='carpenter', stage='staked'))
        try:
            validate(bad,'day-94.json',set(),lots)
        except ValueError as exc:
            require(reason in str(exc), str(exc))
        else:
            raise AssertionError(reason)
    print('PASS rejects unknown lots, skipped mission or night stages and simultaneous builder assignments')


def check_forge(folder,day):
    rules=json.loads((folder/'forge.json').read_bytes())
    sites={s['id']:s['kind'] for s in json.loads((folder/'clearing.json').read_bytes())['objects']}
    nodes=set(rules['outcrop'])
    require(rules['format']==1 and len(nodes)==len(rules['outcrop']) and
            all(sites[k]=='boulder' for k in nodes), 'ore outcrop')
    steps={s['id']:s for m in day['missions'] for s in m['steps']}
    heads=rules['recipes']
    require(steps['tool_heads']['scope']=='each' and steps['tool_heads']['amount']==len(heads)==2 and
            [h['id'] for h in heads]==['iron_axe','iron_pick'], 'one of each head')
    require(0<rules['regrow_seconds']<=86400 and len(nodes)*rules['ore']>=max(
        steps['outcrop_ore']['amount'],8*sum(h['iron'] for h in heads)), 'shared ore supply')
    for h,kind in zip(heads,('pine','boulder')):
        require(0<h['hammer_ms']<=6000 and h['iron']>0 and h['opens'] and
                all(sites[k]==kind and k not in nodes for k in h['opens']), h['id'])
    require(len(rules['soot']['stones_local_cm'])==5 and 0<rules['geode']['guaranteed_by']<=1000,'cat and geodes')
    print('PASS two distinct recipes under six seconds, tools, outcrop supply for eight and Soot positions')


def validate_hunt(data,day):
    steps={s['id']:s for m in day['missions'] for s in m['steps']}
    require(data['format']==1 and {k for k,v in steps.items() if v['scope']=='each'}==
            {'take_sword','take_bow','spin_post','waystone'},'personal gear, post and rune')
    require(day['targets'][steps['waystone']['target']]=={'border':True},'one entrance at the border')
    require(day['targets'][steps['watch_hare']['target']]['radius_cm']==500 and
            steps['watch_hare']['seconds']==3 and steps['clear_glade']['amount']==2,'study and clearing')
    require(0<data['procession_s']<=60 and len(data['walk_home_cm'])>=2,'band leaves by the front door')
    post=data['teaching']
    require(.4<=data.get('roll_protection_s',0)<=.56,'roll protection must include perfect timing and end by cooldown')
    require(post['hits']==3 and steps['spin_post']['amount']==post['hits']+2 and
            0<post['impact_s']<post['turn_s'] and 0<post['reach_cm']<=post['radius_cm'],'quintain')
    mark=data['challenge']
    require(mark['id']=='mark' and 0<mark['rounds']<=20 and
            0<mark['seconds']<=180 and mark['hit']>0,"Wren's Mark")
    names=data['sword_names']
    require(20<=len(names)==len(set(names)) and len(names)%5==0 and
            all(re.fullmatch("[A-Za-z0-9 '-]{1,24}",n) and n==n.strip() for n in names),'sword names')
    targets=data['range']
    require(0<2*targets['rise_s']<targets['on_s'] and len(targets['marks_cm'])>=2,'moving target')
    left=mark['seconds']-(mark['rounds']-1)*targets['on_s']-targets['rise_s']
    require(left>0,'time for every target')
    require(not {'bronze','silver','gold'}&set(mark),'no medals')
    friends=set(data['friends'])
    require(friends.issuperset('fox_kit owl beaver otter hawk goose lamb ferret salamander cat dog goat'.split()),'friends')
    entries={row['id']:row for row in data['species']}
    require(len(entries)==len(data['species']) and 'lesson' not in entries,'unique wildlife')
    require({k:v['shots'] for k,v in entries.items()}==
            dict(hare=1,pheasant=1,doe=2,stag=3,boar=3,fernhopper=1,mossdeer=2,wood_boar=3,
                 fox_kit=0,owl=0),'meadow and forest shot counts')
    wild=data['wildlife']
    require(0<wild['fine']<wild['fine']+wild['fine_bonus']<=1 and 0<wild['special']<=1 and
            0<wild['approach_cos']<=1 and 0<wild['calm_s']<wild['respawn_s'],'wildlife odds and travel')
    for key,species in entries.items():
        require((species['shots']==0)==(key in friends),key)
        require(bool(species['shots'])==all(species.get(k) for k in ('meat','plain','special')),key+' drops')
        bound=6000 if species['place']=='Whisperwood' else 2900
        for key in ['at_cm','bolt_cm']:
            require(len(species[key])==3 and max(map(abs,species[key]))<bound,'wildlife coordinates')


def check_hunt(folder,day):
    data=json.loads((folder/'hunt.json').read_bytes())
    validate_hunt(data,day)
    for path,value in [(('species',0,'shots'),2),(('species',-1,'shots'),1),(('friends',),['owl']),
                       (('challenge','seconds'),9),(('challenge','gold'),60),(('sword_names',0),'Bad/Name'),(('teaching','impact_s'),8),
                       (('roll_protection_s',),.39),(('roll_protection_s',),.6)]:
        bad=deepcopy(data)
        parent=bad
        for k in path[:-1]:
            parent=parent[k]
        parent[path[-1]]=value
        try:
            validate_hunt(bad,day)
        except ValueError:
            continue
        raise AssertionError(path)
    print('PASS one border, personal runes, one best score and no medals, sword names, roll window, calm study, shots and protected friends, nine rejections')


def validate_farm(farm, day, west):
    steps = [step for mission in day['missions'] for step in mission['steps']]
    require([s['id'] for s in steps] == [
        'sow_pouch','first_splash','cut_straw','raise_crow','dress_crow','mend_hat',
        'pull_roots','show_harvest'], 'garden order')
    require([s['id'] for s in steps if s['scope']=='shared']==['cut_straw','raise_crow','mend_hat'], 'garden ownership')
    require(farm['format']==1 and [(s['side'],s['building']) for s in farm['sizes']]==[(2,1),(3,5),(4,15)],
            'garden sizes and Building gates')
    crops = farm['crops']
    require(len(crops)==len({c['id'] for c in crops})==len({c['name'] for c in crops})==9,'distinct crops')
    require([c['id'] for c in crops[:8]]==['cabbage','potato','carrot','turnip','radish','beet','leek','squash'],
            'preserve the eight mystery seeds and their saved indices')
    require(crops[8]['id']=='wheat' and crops[8]['name']=='Wheat' and not crops[8]['seeds'],'field wheat')
    require({c['id'] for c in crops if c['seeds']}=={'cabbage','carrot','potato'},'starter packets')
    require(all(c['days']==1 and c['amount']>=1 and c['grams']>0 and c['seeds']>=0 for c in crops),'crop days')
    odds = [farm[k] for k in ('fine','prize','fineGain','prizeGain')]
    require(min(odds)>0 and sum(odds)<=1 and 1<farm['fineScale']<farm['prizeScale'], 'garden grades')
    require(farm['daySeconds']==600 and 0<farm['seedChance']<=1 and farm['healingDays']>1, 'garden timing')
    require(8<=farm['bedLimit']<=128 and 8<=farm['bagLimit']<=500 and farm['bushes'],'garden storage')
    reach=farm['reach']
    require(all((farm['square']*s['side']/2+farm['clearance'])**2+(1.6*farm['square'])**2 < reach**2
                for s in farm['sizes']), 'reachable after placement')
    require(all(west+10<=q['x']<=farm['border'] and abs(q['y'])<=farm['border']
                for q in farm['bushes']+[farm[k] for k in ('tent','road','bunting','seedTable')]), 'field outside map')
    require(all(s.get('amount',1)==(3 if s['id']=='cut_straw' else 1) and not s.get('per_player') for s in steps),'garden step count')


def check_farm(folder, day):
    farm = json.loads((folder/'farm.json').read_bytes())
    district=json.loads((folder/'village.json').read_bytes())['district']
    west=district['west_edge_cm']
    validate_farm(farm,day,west)
    for section, i, field, value in [('sizes',1,'building',1),('crops',2,'id','potato'),
                                   ('crops',0,'days',0),('bushes',1,'x',40000),
                                   ('crops',8,'id','hay'),('crops',8,'seeds',1),
                                   (None,0,'prizeGain',1),(None,0,'reach',90)]:
        bad=deepcopy(farm)
        (bad[section][i] if section else bad)[field]=value
        try:
            validate_farm(bad,day,west)
        except ValueError:
            continue
        raise AssertionError('accepted invalid field data '+field)
    print('PASS eight bad garden edits rejected, including an unreachable bed and invalid level gate')
    xp=json.loads((folder/'skills.json').read_bytes())['actions']
    require(all(xp[a]['skill']=='farming' for a in ('crop_planted','crop_harvested','bed_watered','farm_help',
                                                    'bush_picked')), 'garden skill')
    print('PASS garden ownership, eight mysteries, starter packets, Building gates, growth, grades and XP')


def validate_cooking(rules,day,plan,produce):
    steps=[s for m in day['missions'] for s in m['steps']]
    require('draft' not in rules, 'unfinished cooking words')
    require([s['id'] for s in steps]==['push_cart','stall_3','first_pot','taste_stew','new_dishes',
                                      'pie_berries','bake_pie'],'cooking order')
    require([(s['type'],s['scope']) for s in steps]==[('together','shared'),('choose','shared'),('use','each'),
            ('do','each'),('make','shared'),('do','each'),('make','each')], 'shared cart and stand, personal food')
    require(steps[4]['amount']==2 and day['targets']['stall']['lot']=='kitchen' and
            steps[4]['target']==steps[2]['target'], 'two real recipe discoveries at the pot')
    require(rules['format']==1 and 1<=rules['bake']<=6 and 1<=rules['simmer']<=6 and rules['minutes']==20 and
            0<rules['mysteryRefill']<rules['refill']<=1 and 5<=rules['saleSeconds']<=600 and
            8<=rules['shelfSize']<=16 and 1<=rules['regrow']<=600 and 1<=rules['rollSeconds']<=60,'cooking timers')
    require(rules['buyers'] and all(rules['buyers']) and rules['apologies'] and all(rules['apologies'])
            and rules['mystery'] and rules['comment'], 'missing customers or voice')
    d=plan['district']
    def street(x,y,z=0):
        return abs(x-d['at_cm'][0])<=d['half_depth_cm'] and abs(y-d['at_cm'][1])<=d['half_width_cm']
    require(street(**rules['cartPark']) and all(street(*day['targets'][k]['at_cm']) for k in ('pot','stove'))
            and math.hypot(*rules['supperTable'].values())<plan['keep_clear_cm'], 'shop or table misplaced')
    patches=rules['berries']
    require(all(len({b[k] for b in patches})==len(patches)==3 for k in ('fruit','pie','model','colour')),
            'three kinds of fruit and pie')
    for b in patches:
        require(re.fullmatch('[0-9a-fA-F]{6}',b['colour']) and not street(**b['at']) and
                d['west_edge_cm']<b['at']['x']<2900 and abs(b['at']['y'])<2900,'invalid fruit')
    require(3<=len(set(rules['basket']))==len(rules['basket']) and set(rules['basket'])<=produce,'starter basket')
    ids={'first_stew','mystery'}
    names={rules['mystery']}
    orders=set()
    food=produce|{b['fruit'] for b in patches}
    for recipe in rules['recipes']:
        items=tuple(sorted(recipe['ingredients']))
        require(identifier(recipe['id']) and recipe['id'] not in ids and recipe['name'] and recipe['name'] not in names,
                'recipe name')
        require(1<=len(items)<=3 and set(items)<=food and items not in orders,'unreachable or duplicate recipe')
        ids.add(recipe['id'])
        names.add(recipe['name'])
        orders.add(items)
    require({len(x) for x in orders}=={1,2,3} and all((b['fruit'],) in orders for b in patches),'recipe variety')


def check_cooking(folder,day,plan):
    read=lambda name:json.loads((folder/(name+'.json')).read_bytes())
    rules=read('cooking')
    food={'Wild berries'}|{c['name'] for c in read('farm')['crops']}|{a['meat'] for a in read('hunt')['species'] if a.get('meat')}
    validate_cooking(rules,day,plan,food)
    for section,i,field,value in [(None,0,'shelfSize',7),(None,0,'minutes',2),('berries',1,'fruit',rules['berries'][0]['fruit']),
                                  ('recipes',2,'id','mystery'),('recipes',0,'ingredients',['Water']),
                                  ('recipes',1,'ingredients',['Leek']*4),('recipes',2,'ingredients',['Carrot','Potato'])]:
        broken=deepcopy(rules)
        (broken[section][i] if section else broken)[field]=value
        try:
            validate_cooking(broken,day,plan,food)
        except ValueError:
            continue
        raise AssertionError('accepted bad cooking data '+field)
    xp=read('skills')['actions']
    require(all(xp[k]['skill']=='cooking' and xp[k]['units']>0 for k in ('dish_cooked','pie_baked')),'cooking XP')
    print('PASS cart, shop, one to three ingredient recipes, three pies, timers, Cooking XP and seven bad data cases')


def check_player_language(world):
    # Older event keys such as family_best are part of the v1 save/log contract.
    # Look for terms that address the players as relatives, including board titles.
    related = re.compile(r"(?i)\b(?:(?:the|your|our|one|whole|each|this) +famil(?:y|ies)|famil(?:y|ies) +(?:board|on the way|members?|records?|stockpile|reward|home))\b")
    for sample in ["Your family has the post", "FAMILY BOARD", "Continue with the family"]:
        require(related.search(sample), 'missed player relationship')
    require(not related.search('family_best') and not related.search("Hazel's family"), 'unrelated copy')
    for path in world.rglob('*.json'):
        data = json.loads(path.read_bytes())
        require(not related.search(json.dumps(data,ensure_ascii=False)), f'{path.name} presumes related players')
    for path in (world.parent/'Source/Village').glob('*.cpp'):
        for literal in re.findall(r'TEXT\("([^"\n]*)"\)',path.read_text(encoding='utf-8')):
            require(not related.search(literal), f'{path.name} presumes related players')
    print('PASS shared records, prompts and story text leave player relationships open')


def camera_subjects(lots,day):
    shots=(Path(__file__).resolve().parents[1]/'Source/Village/CampShots.cpp').read_text(encoding='utf-8')
    shots=shots.split('const FAngle Views[]={',1)[1].split('};',1)[0]
    subjects=re.findall(r'(LotShot|StepShot)\(TEXT\("([^"]+)"\)\)',shots)
    spots={s['id'] for m in day['missions'] for s in m['steps']
           if 'at_cm' in day['targets'].get(s.get('target'),{})}
    def validate_shots(plots,points):
        require(subjects.count(('LotShot','cabin'))==2 and ('StepShot','build_bed') in subjects,
                'missing Homecoming cutaway')
        for kind,name in subjects:
            require(name in (plots if kind=='LotShot' else points),f'unknown camera subject {name}')
    validate_shots(lots,spots)
    for plots,points in ((set(lots)-{'cabin'},spots),(lots,spots-{'build_bed'})):
        try:
            validate_shots(plots,points)
        except ValueError:
            continue
        raise AssertionError('camera accepted a missing subject')
    print('PASS both cabin shots and the garden use named subjects, two missing targets rejected')


def check(folder=STORY):
    check_player_language(folder.parent)
    files = sorted(folder.glob('day-*.json'))
    require(files, 'no day files')
    if folder==STORY:
        require([p.name for p in files if p.name<'day-90']==[f'day-{n:02}.json' for n in range(1,12)], 'eleven tutorial days')
    plan = json.loads((folder.parent/'village.json').read_bytes())
    lots = village(plan)
    for target in ('stockpile','board','wagon','cabin'):
        other=deepcopy(plan)
        item=other[target] if target in other else next(lot for lot in other['lots'] if lot['id']==target)
        item['at_cm']=[0,0,0]
        try: village(other)
        except ValueError: continue
        raise AssertionError('allowed building beside the fire '+target)
    print(f'PASS {len(lots)} lots, full footprints and doors in village, bonfire clear, four invalid moves rejected')
    keys = set()
    for path in files:
        try:
            data = json.loads(path.read_bytes())
            kinds = validate(data,path.name,keys,lots)
            if data['day']==1:
                camera_subjects(lots,data)
                require(all(p['step'] in keys for p in plan['lamps']), 'missing road lantern')
                road=[s for m in data['missions'] for s in m['steps'] if s.get('material')=='stone']
                require(road[0]['type']=='gather' and road[0]['amount']==sum(s['amount'] for s in road[1:]) and
                        len(road)==5, 'mine exactly what the four lanterns need')
            if data['day']==2:
                negative_lessons(data,lots)
            if data['day']==3:
                check_forge(folder.parent,data)
                negative_scenes(data,lots)
            if data['day']==4:
                check_hunt(folder.parent,data)
            if data['day']==5:
                check_farm(folder.parent,data)
            if data['day']==6:
                check_cooking(folder.parent,data,plan)
            if data['day']==90:
                require(data.get('test_only') and kinds==KINDS and len(data['missions'])==3, 'practice coverage')
                negative(data)
            if data["day"]==94:
                negative_lots(data,lots)
        except (KeyError, AttributeError, ValueError, TypeError) as exc:
            raise SystemExit(f'{path.name} - {exc}') from exc
        print(f"PASS {path.name} - {len(data['missions'])} missions, {len(kinds)} step types")


if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('folder',nargs='?',type=Path,default=STORY)
    check(parser.parse_args().folder)
