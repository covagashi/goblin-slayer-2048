import json,sys,glob,statistics as stt,collections
def pct(a,p):
    a=sorted(a); 
    if not a: return None
    k=(len(a)-1)*p/100; f=int(k); c=min(f+1,len(a)-1); return round(a[f]+(a[c]-a[f])*(k-f),1)
def chapter_summary(D, name):
    """Chapter runs: wins, length, how they end, stars."""
    n=len(D)
    wins=[d for d in D if d['won']]
    mv=[d['moves'] for d in D]; wmv=[d['moves'] for d in wins]
    reasons=collections.Counter(d['reason'] for d in D)
    stars=collections.Counter(d.get('stars',0) for d in wins)
    print("==",name,"n=",n,"(chapter %d)"%D[0].get('chapter',0))
    print(" win%%=%.1f"%(100*len(wins)/n), "end",dict(reasons))
    print(" moves p10/med/p90 (all)",pct(mv,10),pct(mv,50),pct(mv,90)," wins only",pct(wmv,10),pct(wmv,50),pct(wmv,90))
    reached=[d for d in D if d.get('boss_reached')]
    if reached or D[0].get('boss_hp_max',0):
        bw=[d for d in reached if d['won']]
        print(" boss: reached %d%% | win%% given reached %.1f | spawn move med %s | fight length (moves) med %s p90 %s | dmg by merge/bomb hits %.1f/%.2f | abilities/run %.2f skipped %.2f | fake hits %.2f stings %.2f | boss hp left when lost med %s"%(
            100*len(reached)/n, 100*len(bw)/max(1,len(reached)), pct([d['boss_spawn_move'] for d in reached],50),
            pct([d['boss_moves'] for d in reached],50), pct([d['boss_moves'] for d in reached],90),
            stt.mean(d['boss_hits_merge'] for d in D), stt.mean(d['boss_hits_bomb'] for d in D),
            stt.mean(d['abilities'] for d in D), stt.mean(d['abilities_skipped'] for d in D), stt.mean(d['fake_hits'] for d in D), stt.mean(d['stings'] for d in D),
            pct([d['boss_hp_left'] for d in reached if not d['won']],50)))
        print(" boss: player HP when it appears med %s p10 %s p90 %s"%(pct([d['boss_spawn_hp'] for d in reached],50),pct([d['boss_spawn_hp'] for d in reached],10),pct([d['boss_spawn_hp'] for d in reached],90)))
    print(" stars among wins",{k:stars.get(k,0) for k in (1,2,3)}," mean kills %.1f chests %.2f hordes %.2f"%(stt.mean(d['kills'] for d in D),stt.mean(d.get('chests_opened',0) for d in D),stt.mean(d.get('hordes',0) for d in D)))

if sys.argv[1:2]==["--table"]:
    # one markdown row per file: tools/balance/agg.py --table build/balance/greedy_cap_1_none.jsonl ...
    print("| archivo | n | victorias | mov p10/med/p90 | fin | estrellas 1/2/3 |")
    print("|---|---|---|---|---|---|")
    for f in sys.argv[2:]:
        D=[json.loads(l) for l in open(f)]; n=len(D); wins=[d for d in D if d['won']]
        st=collections.Counter(d.get('stars',0) for d in wins)
        mv=[d['moves'] for d in D]
        print("| %s | %d | %.1f%% | %s/%s/%s | %s | %d/%d/%d |"%(f.split('/')[-1].replace('.jsonl',''),n,100*len(wins)/n,pct(mv,10),pct(mv,50),pct(mv,90),dict(collections.Counter(d['reason'] for d in D)),st.get(1,0),st.get(2,0),st.get(3,0)))
    sys.exit(0)
def endless_summary(D, name):
    """Endless runs: how long they last, hordes survived, top rank and the milestones reached (each counts once per run)."""
    n=len(D)
    mv=[d['moves'] for d in D]; hd=[d['hordes'] for d in D]; mr=[d['max_rank'] for d in D]; sc=[d.get('score',0) for d in D]
    reasons=collections.Counter(d['reason'] for d in D)
    print("==",name,"n=",n,"(endless)")
    print(" end",dict(reasons)," never ended (cap) %d"%reasons.get('cap',0)," softlock %d"%sum(1 for d in D if d.get('softlock')))
    print(" moves p10/med/p90",pct(mv,10),pct(mv,50),pct(mv,90),"max",max(mv)," | share >170 moves %.0f%%"%(100*sum(1 for x in mv if x>170)/n))
    print(" hordes survived p10/med/p90",pct(hd,10),pct(hd,50),pct(hd,90),"max",max(hd)," | score p10/med/p90",pct(sc,10),pct(sc,50),pct(sc,90))
    print(" max rank p10/med/p90",pct(mr,10),pct(mr,50),pct(mr,90),"dist",sorted(collections.Counter(mr).items()))
    ids=[]
    for d in D:
        for k in d.get('milestones',{}):
            if k not in ids: ids.append(k)
    per=stt.mean(len(d.get('milestones',{})) for d in D)
    print(" milestones per run %.2f"%per, {k:"%d%%"%(100*sum(1 for d in D if k in d.get('milestones',{}))/n) for k in ids})
    print(" kills med %s, level med %s, buys/run %.1f"%(pct([d['kills'] for d in D],50),pct([d['level'] for d in D],50),stt.mean(len(d['buys']) for d in D)),dict(collections.Counter(b for d in D for b in d['buys'])))
    print(" shops/run %.1f, bombs used/run %.2f, crush dmg/run %.1f, horde dmg/hit %.2f"%(stt.mean(d['shops'] for d in D),stt.mean(d.get('bombs_used',0) for d in D),stt.mean(d['crush_dmg'] for d in D),sum(d['horde_dmg'] for d in D)/max(1,sum(d['horde_hits'] for d in D))))

def campaign_summary(D, name):
    """Whole Story runs (chapters 1 to 6 in order with permanent upgrades between runs)."""
    n=len(D)
    done=[d for d in D if d.get('completed')]
    print("==",name,"n=",n,"campaigns")
    print(" completed %.1f%% | runs to finish (completed only) p10/med/p90 %s/%s/%s | runs overall med %s"%(100*len(done)/n,pct([d['runs'] for d in done],10),pct([d['runs'] for d in done],50),pct([d['runs'] for d in done],90),pct([d['runs'] for d in D],50)))
    for c in range(1,7):
        tries=[sum(1 for x in d['chapters'] if x==c) for d in D if c in d['chapters']]
        reached=len(tries)
        wins=sum(1 for d in D for x,w in zip(d['chapters'],d['wins']) if x==c and w)
        att=sum(1 for d in D for x in d['chapters'] if x==c)
        print("  chapter %d: reached %d%% | attempts per campaign that reaches it mean %.1f med %s | win rate per attempt %.1f%%"%(c,100*reached//n,stt.mean(tries) if tries else 0,pct(tries,50),100*wins/max(1,att)))
    for item in ("shield","bomb","poison","rope","fireScroll"):
        got=[min(u[1] for u in d['unlocks_at'] if u[0]==item) for d in D if any(u[0]==item for u in d['unlocks_at'])]
        print("  %s opens: %d%% of campaigns, at run med %s"%(item,100*len(got)//n,pct(got,50)))
    print(" stars when the campaign ends mean %.1f"%stt.mean(d['total_stars'] for d in D))

for f in sys.argv[1:]:
    D=[json.loads(l) for l in open(f)]
    n=len(D)
    if 'campaign' in D[0]:
        campaign_summary(D, f.split('/')[-1]); continue
    if D[0].get('endless'):
        endless_summary(D, f.split('/')[-1]); continue
    if D[0].get('chapter',0)>0:
        chapter_summary(D, f.split('/')[-1]); continue
    print("==",f.split('/')[-1],"n=",n)
    mv=[d['moves'] for d in D]; mr=[d['max_rank'] for d in D]
    print(" win%%=%.1f"%(100*sum(d['won'] for d in D)/n), "reasons",dict(collections.Counter(d['reason'] for d in D)))
    print(" moves p10/med/p90",pct(mv,10),pct(mv,50),pct(mv,90), " maxrank p10/med/p90",pct(mr,10),pct(mr,50),pct(mr,90), "rank dist",sorted(collections.Counter(mr).items()))
    fh=[d['first_horde'] for d in D if d['first_horde']>=0]; print(" first horde med",pct(fh,50),"hits/run",round(stt.mean(d['horde_hits'] for d in D),2),"mean dmg/hit",round(sum(d['horde_dmg'] for d in D)/max(1,sum(d['horde_hits'] for d in D)),2), "share hits at cap8 %.0f%%"%(100*sum(x>=8 for d in D for x in d['horde_dmg_list'])/max(1,sum(d['horde_hits'] for d in D))), "crush dmg/run",round(stt.mean(d['crush_dmg'] for d in D),2))
    for i in range(4):
        L=[d['horde_dmg_list'][i] for d in D if len(d['horde_dmg_list'])>i]; print("  hit#%d (n=%d) med dmg %s"%(i+1,len(L),pct(L,50)), end="")
    print()
    for m in ['15','30','45','60','75','100','150','200']:
        alive=[d['hp_at'][m] for d in D if m in d['hp_at']]
        allv=[d['hp_at'].get(m, 0 if d['moves']<int(m) and not d['won'] else None) for d in D]; allv=[x for x in allv if x is not None]
        lv=[d['lvl_at'][m] for d in D if m in d['lvl_at']]; gb=[d['goblins_at'][m] for d in D if m in d['goblins_at']]
        print("  move %s: reached %d%%, HP med(reached) %s, HP med(all,dead=0) %s, level med %s, goblins on board med %s"%(m,100*len(alive)//n,pct(alive,50),pct([max(0,x) for x in allv],50),pct(lv,50),pct(gb,50)))
    ge=[d['gold_earned'] for d in D]; print(" gold earned/run mean %.0f med %s (start gold %d), spent mean %.0f, chests/run %.2f"%(stt.mean(ge),pct(ge,50),D[0]['start_gold'],stt.mean(d['gold_spent'] for d in D),stt.mean(d['chests'] for d in D)))
    sh=sum(d['shops'] for d in D); sg=[g for d in D for g in d['shop_gold']]
    print(" shops/run %.2f, runs with >=1 shop %d%%, no-room %d, gold at shop spawn med %s; >=50: %d%% >=120: %d%% >=150: %d%% >=250: %d%%; affordable-offer visits %d/%d"%(sh/n,100*sum(d['shops']>0 for d in D)//n,sum(d['shop_no_room'] for d in D),pct(sg,50),*(100*sum(g>=t for g in sg)//max(1,len(sg)) for t in (50,120,150,250)),sum(d['shop_affordable'] for d in D),sh))
    print(" bombs used/run %.2f, bomb kills/run %.2f"%(stt.mean(d.get('bombs_used',0) for d in D),stt.mean(d.get('bomb_kills',0) for d in D)))
    print(" buys",dict(collections.Counter(b for d in D for b in d['buys'])), "final level med",pct([d['level'] for d in D],50),"kills med",pct([d['kills'] for d in D],50))
    for r in ['8','16','32','64','128']:
        L=[d['first_rank_at'][r] for d in D if r in d['first_rank_at']]
        print("  first max-rank %s at move med %s (%d%% runs)"%(r,pct(L,50),100*len(L)//n),end=";")
    print()
