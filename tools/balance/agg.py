import json,sys,glob,statistics as stt,collections
def pct(a,p):
    a=sorted(a); 
    if not a: return None
    k=(len(a)-1)*p/100; f=int(k); c=min(f+1,len(a)-1); return round(a[f]+(a[c]-a[f])*(k-f),1)
for f in sys.argv[1:]:
    D=[json.loads(l) for l in open(f)]
    n=len(D); print("==",f.split('/')[-1],"n=",n)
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
    xp=[d['xp'] for d in D]; print(" XP/run mean %.1f med %s p90 %s  -> runs for 12100 XP: %.0f"%(stt.mean(xp),pct(xp,50),pct(xp,90),12100/stt.mean(xp)))
    ge=[d['gold_earned'] for d in D]; print(" gold earned/run mean %.0f med %s (start gold %d), spent mean %.0f, chests/run %.2f"%(stt.mean(ge),pct(ge,50),D[0]['start_gold'],stt.mean(d['gold_spent'] for d in D),stt.mean(d['chests'] for d in D)))
    sh=sum(d['shops'] for d in D); sg=[g for d in D for g in d['shop_gold']]
    print(" shops/run %.2f, runs with >=1 shop %d%%, no-room %d, gold at shop spawn med %s; >=50: %d%% >=120: %d%% >=150: %d%% >=250: %d%%; affordable-offer visits %d/%d"%(sh/n,100*sum(d['shops']>0 for d in D)//n,sum(d['shop_no_room'] for d in D),pct(sg,50),*(100*sum(g>=t for g in sg)//max(1,len(sg)) for t in (50,120,150,250)),sum(d['shop_affordable'] for d in D),sh))
    print(" buys",dict(collections.Counter(b for d in D for b in d['buys'])), "final level med",pct([d['level'] for d in D],50),"kills med",pct([d['kills'] for d in D],50))
    for r in ['8','16','32','64','128']:
        L=[d['first_rank_at'][r] for d in D if r in d['first_rank_at']]
        print("  first max-rank %s at move med %s (%d%% runs)"%(r,pct(L,50),100*len(L)//n),end=";")
    print()
