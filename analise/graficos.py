"""Recalcula os gráficos de evolução, comparação, erros por pista e reutilização."""
import csv, gzip, json, sys, zipfile
from pathlib import Path
from hashlib import sha256
from statistics import mean, median
from collections import defaultdict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


raiz=Path(__file__).resolve().parents[1]
pesq=raiz/'dados'
comp=pesq/'autosync'
out=Path(sys.argv[1])
matriz=pesq/'matriz/rodadas.zip'
fig=out/'figuras'
dados=out/'tabelas'
for d in [fig,dados]:d.mkdir(parents=True,exist_ok=True)
manifesto={'origens':{},'figuras':{}}
def hashde(b):return sha256(b).hexdigest()
def origem(f,esperado=None):
    b=f.read_bytes()
    h=hashde(b)
    if esperado:assert h==esperado
    nome=f.relative_to(raiz).as_posix()
    manifesto['origens'][nome]=h
    return b
def tabela(nome,rows):
    with (dados/(nome+'.csv')).open('w',encoding='utf-8-sig',newline='') as fp:
        w=csv.DictWriter(fp,fieldnames=list(rows[0]))
        w.writeheader();w.writerows(rows)
def salvar(f,n):
    f.savefig(fig/(n+'.pdf'),bbox_inches='tight',pad_inches=.065,metadata={'CreationDate':None,'ModDate':None})
    if n == 'evolucao':
        f.savefig(fig/'evolucao.png', bbox_inches='tight', pad_inches=.065, dpi=180)
    plt.close(f)
    manifesto['figuras'][n+'.pdf']=hashde((fig/(n+'.pdf')).read_bytes())
def eixos(ax,orient='y'):
    for sp in ('right','top'):ax.spines[sp].set_visible(False)
    ax.grid(axis=orient,color='#d7dfe1',lw=.55)
    ax.set_axisbelow(True)
def fmt(x):return ('%.2f'%x).replace('.',',')
verde='#006866';ferrugem='#af4116';tinta='#233842';cinza='#48606c'
plt.rcParams.update({'font.size':9,'text.color':tinta,'axes.labelcolor':tinta,'axes.edgecolor':cinza,
    'axes.linewidth':.65,'xtick.color':tinta,'ytick.color':tinta,'legend.frameon':False,'pdf.fonttype':42,
    'legend.fontsize':8.6,'axes.titlesize':9.6,'axes.titleweight':'bold','axes.titlepad':8,
    'xtick.major.size':3,'ytick.major.size':3,'xtick.labelsize':8.6,'ytick.labelsize':8.6})
# Nota a nota. O índice interno inicia em zero. O gráfico começa em um.
r3='20260731T131345000Z-a2c24e25'
native={r['case']:r for r in map(json.loads,gzip.decompress(origem(comp/'pulso_native.jsonl.gz')).splitlines()) if r['run']==r3}
casos=['jitter_moderate_positive_140','holdout_shift_sixty_ms_rejected','holdout_lane_cancellation_rejected','holdout_lane_concentrated_outliers_rejected']
assert len(native)==23 and all(t['integral'] for t in native.values())
origem(matriz)
manifesto['matriz']={'rodada':r3,'casos':{}}
series=[];pistas=[]
with zipfile.ZipFile(matriz) as z:
    for j,caso in enumerate(casos):
        fn=f'runs/{r3}/cases/{caso}/experiment_log.jsonl'
        raw=z.read(fn);ref=native[caso]
        assert hashde(raw)==ref['artifact_sha256']['experiment_log'] and ref['valid']
        eventos=list(map(json.loads,raw.splitlines()))
        assert eventos[0]['event']=='match_start' and eventos[-1]['event']=='match_end'
        assert len({(e['run_id'],e['case_id'],e['match_runtime_id']) for e in eventos})==1
        assert eventos[0]['case_id']==caso and eventos[0]['run_id']==r3
        q=sorted([e for e in eventos if e['event']=='judgement'],key=lambda x:x['note_index'])
        assert [e['note_index'] for e in q]==list(range(96))
        g=eventos[-1]['auto_calibration']['holdout_validation']
        assert g['passed']==ref['product_persisted']==(j==0)
        assert g['candidate_offset_ms']==140 and g['numeric_sample_count']==16
        assert g['errors']==ref['holdout_errors'] and g['reason']==ref['reason']
        dados_nota=[]
        for i,e in enumerate(q):
            C=e['note_applied_total_offset_ms'];U=e['input_event_time_ms'];T=e['note_chart_time_ms'];d=e['active_target_diff_ms']
            assert e['is_holdout_note']==(i>=80) and e['event_time_basis']=='scheduled'
            assert T+C==e['note_target_time_ms'] and T+C-U==d==e['diff_ms']
            dados_nota.append(dict(caso=caso,nota=i+1,pista=1+int(e['lane']),holdout=int(i>=80),T_ms=T,U_ms=U,atraso_ms=U-T,ajuste_ms=C,residuo_ms=d))
        mudancas=[[n['nota'],n['ajuste_ms']] for i,n in enumerate(dados_nota) if i==0 or dados_nota[i-1]['ajuste_ms']!=n['ajuste_ms']]
        assert mudancas==[[i+1,c] for i,c in ref['history']]
        assert mudancas==([[1,0],[15,140],[22,135],[55,140]] if j==0 else [[1,0],[15,140]])
        hold=dados_nota[80:]
        erros=[n['residuo_ms'] for n in hold]
        B=abs(median(erros))
        assert B==g['absolute_median_ms']==ref['holdout_B']
        assert all(n['ajuste_ms']==140 for n in hold)
        for k in range(1,5):
            ds=[n['residuo_ms'] for n in hold if n['pista']==k]
            m=median(ds)
            assert m==g['lane_timing_stats'][k-1]['timing_stats']['signed_median_ms']
            pistas.append(dict(caso=caso,pista=k,n=len(ds),mediana_ms=m,B_global_ms=B))
        manifesto['matriz']['casos'][caso]=dict(arquivo=fn,sha256=hashde(raw),alteracoes=mudancas,B_ms=B,med_abs_ms=median(map(abs,erros)),erros=g['errors'],persistiu=ref['product_persisted'],reutilizavel_ms=ref['effective'])
        series.append(dados_nota)
tabela('notas_R3',sum(series,[]));tabela('pistas_R3',pistas)

f,axs=plt.subplots(2,1,figsize=(6.05,4.14))
f.subplots_adjust(hspace=.56,left=.102,right=.985,bottom=.12,top=.86)
for j,ax in enumerate(axs):
    eixos(ax)
    xs=[n['nota'] for n in series[j]]
    ax.axvspan(80.5,96.5,fc='#e1eeeb',zorder=-2)
    ax.axvline(80.5,ls='--',color=cinza,lw=.75)
    ax.scatter(xs,[n['atraso_ms'] for n in series[j]],s=8,edgecolors=ferrugem,facecolors='white',lw=.75,label='Atraso programado do toque',zorder=3)
    ax.step(xs,[n['ajuste_ms'] for n in series[j]],where='mid',c=verde,lw=1.65,label='Ajuste aplicado à nota',zorder=4)
    ax.set(xlim=(.5,96.5),ylim=(-9,224),yticks=[0,50,100,150,200],xticks=[1,15,22,40,55,70,81,96],ylabel='Tempo (ms)')
    ax.text(88.5,25,'Holdout',ha='center',fontsize=8,color=cinza)
    ax.set_title(['(a) Variação em torno de +140 ms. Ajuste salvo.','(b) Atraso de +200 ms no trecho final. Gravação recusada.'][j],loc='left')
    if j==0:
        for x,y,tx,ty in [(18,140,14,187),(38,135,38,57),(67,140,67,187)]:
            ax.annotate('+'+str(y),xy=(x,y),xytext=(tx,ty),ha='center',color=verde,fontsize=8.3,weight='bold',arrowprops={'arrowstyle':'-','color':verde,'lw':.75})
    else:
        ax.text(40,101,'+140 ms',color=verde,fontsize=8.3,weight='bold')
        ax.annotate('',(90,200),(90,140),arrowprops={'arrowstyle':'<->','color':tinta,'lw':.9,'shrinkA':0,'shrinkB':1})
        ax.text(89,171,'60',ha='right',va='center',fontsize=8,weight='bold')
axs[0].legend(ncols=2,loc='lower center',bbox_to_anchor=(.5,1.18),borderaxespad=0)
axs[1].set_xlabel('Ordem da nota na partida')
salvar(f,'evolucao')

f,ax=plt.subplots(figsize=(5.95,2.28))
eixos(ax)
for sig in [35,-35]:ax.axhline(sig,color=cinza,ls=(0,(4,3)),lw=.95,label='Limites por pista' if sig>0 else None)
ax.axhline(0,color=cinza,lw=.85)
for j,(caso,nome,cor,mark) in enumerate(zip(casos[2:],['Erros de sinais opostos','Atrasos na terceira pista'],[verde,ferrugem],['o','s'])):
    for row in [x for x in pistas if x['caso']==caso]:
        x=row['pista']+(-.115 if j==0 else .115);y=row['mediana_ms']
        ax.vlines(x,0,y,color=cor,lw=1.6)
        ax.plot(x,y,marker=mark,ls='',ms=5.4,color=cor,label=nome if row['pista']==1 else None)
        ax.text(x,y+(5 if y>=0 else -5),('%+g'%y if y else '0').replace('-','−'),color=cor,fontsize=8.3,ha='center',va='bottom' if y>=0 else 'top',weight='bold')
ax.set(xlim=(.5,4.5),xticks=[1,2,3,4],xticklabels=['Pista 1','Pista 2','Pista 3','Pista 4'],ylim=(-94,66),yticks=[-70,-35,0,35],ylabel='Mediana assinada (ms)')
ax.legend(ncols=3,loc='lower center',bbox_to_anchor=(.5,1.005),handletextpad=.4,columnspacing=1,fontsize=8.2)
salvar(f,'pistas')

# As médias são recalculadas sobre as 32 sementes de cada continuação.
res=comp/'resultados'
audit=json.loads(origem(res/'validacao_independente.json'))
for name,digest in audit['sha256'].items():origem(res/name,digest)
pares=defaultdict(list)
def chave(r):return tuple(r[k] for k in ('cohort','run','case','continuation'))
with gzip.open(res/'sementes.csv.gz','rt',encoding='utf-8-sig',newline='') as fp:
    for r in csv.DictReader(fp):pares[chave(r)].append(r)
with (res/'pares.csv').open(encoding='utf-8-sig',newline='') as fp:
    linhas=list(csv.DictReader(fp))
assert len(linhas)==len(pares)==158
for l in linhas:
    v=pares[chave(l)]
    assert len({r['seed'] for r in v})==len(v)==32
    for campo in ['pulso_med_abs','sm_med_abs','delta_med_abs']:
        assert abs(mean(float(r[campo]) for r in v)-float(l[campo]))<1e-8
novos={(l['case'],l['continuation']):l for l in linhas if l['cohort']=='novo'}
assert len(novos)==11
ordem=['fixed_p0','fixed_p40','fixed_m40','fixed_p80','fixed_m80','jitter_p40','outliers_p40','fixed_p100','fixed_m100','shift_p40','shift_p40']
nomes=['0 ms','+40 ms','−40 ms','+80 ms','−80 ms','+40 ms com variação','+40 ms com extremos','+100 ms','−100 ms','+40 → +100 ms, mantém','+40 → +100 ms, retorna']
rows=[]
for i,(caso,nome) in enumerate(zip(ordem,nomes)):
    l=novos[caso,'retorno' if i==10 else 'terminal']
    rows.append(dict(cenario=nome,**{k:l[k] for k in ['case','continuation','online_pulso_first_note','online_sm_first_note','online_pulso_first_ms','online_sm_first_ms','pulso_med_abs','sm_med_abs','delta_med_abs']}))
tabela('comparacao',rows)
def pareado(data,k1,k2,lab1,lab2,xlabel,limits,ticks,altsize):
    f,ax=plt.subplots(figsize=(6.05,altsize))
    f.subplots_adjust(left=.335,right=.9)
    eixos(ax,'x')
    ax.spines['left'].set_visible(False)
    ax.tick_params(axis='y',length=0,pad=8)
    for i,r in enumerate(data):
        l,m=map(float,(r[k1],r[k2]))
        if i%2==0:ax.axhspan(i-.49,i+.49,fc='#f3f6f6',zorder=-3)
        ax.plot([l,m],[i,i],color=cinza,lw=1,zorder=1)
        ax.plot(l,i,marker='o',mfc='white',mec=verde,mew=1.45,ms=6.6,zorder=3,ls='',label=lab1 if i==0 else None)
        ax.plot(m,i,marker='^',color=ferrugem,ms=3.85,zorder=4,ls='',label=lab2 if i==0 else None)
        if abs(l-m)<=.001:
            ax.annotate(fmt(l),(l,i),xytext=(7,0),textcoords='offset points',va='center',fontsize=8.1)
        elif abs(l-m)<22:
            ax.annotate(fmt(m),(m,i),xytext=(-7,0),textcoords='offset points',ha='right',va='center',color=ferrugem,fontsize=8)
            ax.annotate(fmt(l),(l,i),xytext=(7,0),textcoords='offset points',va='center',color=verde,fontsize=8)
        else:
            for val,c in [(l,verde),(m,ferrugem)]:
                ax.annotate(fmt(val),(val,i),xytext=(7,0),textcoords='offset points',va='center',color=c,fontsize=8,bbox=dict(boxstyle='square,pad=.08',facecolor='white',edgecolor='none'))
    ax.set(ylim=(len(data)-.45,-.56),xlim=limits,xticks=ticks,yticks=list(range(len(data))),yticklabels=[r['cenario'] for r in data],xlabel=xlabel)
    ax.legend(loc='lower center',bbox_to_anchor=(.45,1.01),ncols=2,handlelength=.9,columnspacing=1.7)
    return f
# O primeiro efeito é consultado na partida de aquisição, sem duplicar as continuações.
f,ax=plt.subplots(figsize=(6.15,3.07))
f.subplots_adjust(left=.3,right=.98)
eixos(ax,'x')
ax.spines['left'].set_visible(False)
ax.tick_params(axis='y',length=0,pad=6)
for i,row in enumerate(rows[1:10]):
    u=row['online_pulso_first_note']; v=row['online_sm_first_note']
    assert u and float(row['online_pulso_first_ms'])==3000+500*(int(u)-1)
    assert (not v)==(row['case'] in ('fixed_p100','fixed_m100'))
    if i%2==0:ax.axhspan(i-.49,i+.49,fc='#f2f6f6',zorder=-3)
    if v:
        assert float(row['online_sm_first_ms'])==3000+500*(int(v)-1)
        ax.plot([int(u),int(v)],[i,i],lw=1,color='#768b90')
        ax.plot(int(v),i,marker='^',c=ferrugem,ms=5.5,ls='',label='AutoSync Song' if i==0 else None)
        ax.annotate(v,(int(v),i),xytext=(6,0),textcoords='offset points',va='center',color=ferrugem,fontsize=8.1)
    else:
        ax.text(19,i,'AutoSync sem mudança',color=ferrugem,fontsize=7.6,va='center')
    ax.plot(int(u),i,marker='o',color=verde,ms=5.2,ls='',label='PULSO' if i==0 else None)
    ax.annotate(u,(int(u),i),xytext=(-6,0),textcoords='offset points',va='center',ha='right',color=verde,fontsize=8.1)
assert not rows[0]['online_sm_first_note'] and not rows[0]['online_pulso_first_note']
ax.set(ylim=(8.53,-.53),xlim=(1,31.6),xticks=[1,5,10,15,20,25,30],yticks=list(range(9)),
       yticklabels=nomes[1:9]+['+40 → +100 ms'],xlabel='Primeira nota que recebeu a correção')
ax.legend(loc='lower center',bbox_to_anchor=(.47,1.0),ncols=2,handlelength=.9,columnspacing=1.7)
salvar(f,'pares')
# Conferência das 7.000 decisões do ensaio já encerrado.
b=pesq/'reuso'
doc=json.loads(origem(b/'resultados.json'))
reps=defaultdict(list)
for r in map(json.loads,origem(b/'repeticoes.jsonl',doc['raw_rows_sha256']).splitlines()):reps[r['case_id']].append(r)
titulos={'stable':'Viés estável','reversal_persists':'Queda persistente','reversal_temporary':'Queda temporária','reversal_after_gate':'Queda após o teste','boundary_below':'Resíduo de 22 ms','boundary_above':'Resíduo de 28 ms','stable_five_misses':'Cinco notas perdidas'}
rows=[]
for caso in doc['cases']:
    k=caso['case_id'];v=reps[k]
    assert len(v)==len({r['replication'] for r in v})==1000 and sum(r['accepted'] for r in v)==caso['passed']
    g=mean(r['gate_error_ms'] for r in v);a=mean(r['comparator_error_ms'] for r in v)
    assert abs(g-caso['followup_absolute_error_gate_ms'])<1e-8 and abs(a-caso['followup_absolute_error_always_use_ms'])<1e-8
    rows.append(dict(cenario=titulos[k],id=k,aceitos=caso['passed'],validacao=g,direto=a))
assert len(rows)==7
tabela('reuso',rows)
f=pareado(rows,'validacao','direto','Com validação','Adoção direta','Erro absoluto médio do ajuste reutilizado (ms)',(-5,167),[0,35,70,105,140],2.9)
salvar(f,'reuso')
manifesto['verificacoes']=dict(continuacoes=len(linhas),pares_de_sementes=sum(map(len,pares.values())),decisoes=sum(map(len,reps.values())))
(dados/'origens.json').write_text(json.dumps(manifesto,indent=2,ensure_ascii=False),encoding='utf8')
print(f'Comparação de {len(linhas)} continuações e {sum(map(len, reps.values()))} decisões de reutilização.')
