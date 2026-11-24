import csv, os, re, json, math, sys
from collections import defaultdict, Counter
BASE='/home/francesco_astolfi/tesi/lab-jpacman'
T=BASE+'/tabelle/20261115-203116'  # JVM distinte: una JVM (e una coda) per partita
runs=[]
for line in open(T+'/corse.txt'):
    lab,d,cmd=line.rstrip('\n').split('\t')
    p=float(re.search(r'p=([\d.]+)',lab).group(1)); N=int(re.search(r'paralleli=(\d+)',lab).group(1))
    runs.append((p,N,d))
out=[]
for p,N,d in runs:
    r={'p':p,'N':N}
    summ={}
    for l in open(f'{T}/misure/p={p:g},paralleli={N}.txt'.replace('p=0.0001','p=0.0001')):
        k,v=l.strip().split('='); summ[k]=float(v)
    r['summ']=summ
    games=list(csv.DictReader(open(d+'/partite.csv')))
    r['games']=games
    tau=[float(x) for x in open(d+'/durate.txt') if x.strip()]
    r['tau']=tau
    # prima sessione di ogni JVM (a freddo) e successive
    tf=[];tn=[]
    for g in games:
        f=f"{d}/partite/{g['partita']}/durate.txt"
        t=[float(x) for x in open(f) if x.strip()] if os.path.exists(f) else []
        if t: tf.append(t[0]); tn+=t[1:]
    r['tau_first']=tf; r['tau_next']=tn
    # per-thread methods
    meth=defaultdict(dict)
    for row in csv.DictReader(open(d+'/tutti-metodi.csv')):
        m=row['metodo']
        for key,pat in [('lm','nl.tudelft.jpacman.level.Level.move('),('run','Level$NpcMoveTask.run('),('nm','Ghost.nextMove('),('gm','game.Game.move(')]:
            if m.startswith(pat) or (pat in m and key!='lm'):
                meth[(row['partita'],row['thread'])][key]=(float(row['chiamate']),float(row['tempoTotaleNs']))
    win={}
    for row in csv.DictReader(open(d+'/tutti-thread.csv')):
        win[(row['partita'],row['thread'])]=(float(row['primaMs']),float(row['ultimaMs']))
    gh=[];pac=[]
    for key,mm in meth.items():
        if 'run' in mm:
            w=win.get(key); gh.append(dict(key=key,win=w,**{k:v for k,v in mm.items()}))
        elif key[1].startswith('partita-') and 'lm' in mm:
            w=win.get(key); pac.append(dict(key=key,win=w,**mm))
    r['gh']=gh; r['pac']=pac
    # states per game
    st={}
    for g in games:
        f=f"{d}/partite/{g['partita']}/richieste.tsv"
        st[g['partita']]=[l.split('\t')[1:] for l in open(f).read().splitlines() if l]
    r['states']=st
    # moves per game
    mv=list(csv.DictReader(open([d+'/'+x for x in os.listdir(d) if x.startswith('fantasmi_') and x.endswith('.csv')][0])))
    r['moves']=mv
    # log delle JVM: una per partita (jvm=distinte), ognuna con la propria coda
    qs=[]; drop=0; kq=None
    for g in games:
        log=open(f"{d}/partite/{g['partita']}/partita.log",errors='replace').read()
        m=re.findall(r'(?:in coda|queued): (\d+)/(\d+)',log)
        qs.append([int(a) for a,_ in m])
        if m: kq=int(m[0][1])
        drop+=log.count('richiesta scartata')+log.count('request dropped')
    r['qseq']=qs; r['drop']=drop; r['kq']=kq
    # finestra di ogni partita (thread partita-1 della sua JVM; i tempi sono relativi alla JVM)
    jw=[]
    for row in csv.DictReader(open(d+'/tutti-thread.csv')):
        if row['thread'].startswith('partita-'): jw.append((float(row['primaMs']),float(row['ultimaMs'])))
    r['jvmwin']=jw
    out.append(r)
import pickle; pickle.dump(out,open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'data.pkl'),'wb'))
for r in out: print(r['p'],r['N'],len(r['games']),len(r['tau']),len(r['gh']),len(r['pac']),sum(map(len,r['qseq'])),r['drop'],r['kq'],len(r['jvmwin']))
