from pathlib import Path
import hashlib,json,csv,gzip,sys
raiz=Path(__file__).resolve().parents[1]
p=raiz/'dados'
s=p/'autosync'
d=Path(sys.argv[1])/'tabelas'
orig=d/'origens.json'
info=json.loads(orig.read_text('utf8'))
def origem(f):
    nome=f.relative_to(raiz).as_posix()
    hash_=hashlib.sha256(f.read_bytes()).hexdigest()
    assert info['origens'].get(nome,hash_)==hash_
    info['origens'][nome]=hash_
    return f
def ler(f):return json.loads(origem(f).read_text('utf-8-sig'))
def tabela(nome,dados):
    with (d/(nome+'.csv')).open('w',newline='',encoding='utf-8-sig') as f:
        w=csv.DictWriter(f,fieldnames=dados[0].keys())
        w.writeheader()
        w.writerows(dados)
with gzip.open(origem(s/'pulso_native.jsonl.gz'),'rt',encoding='utf8') as fp:A=[json.loads(x) for x in fp]
rodadas=[]
for i,run in enumerate(sorted(set(r['run'] for r in A)),1):
    R=[r for r in A if r['run']==run]
    g=[r for r in R if r['expected_outcome'] in {'session_only','persist','revalidation_confirmed'}]
    v=[r for r in g if r['valid']]
    assert len(R)==23 and len(g)==13 and all(r['candidate']==r['nominal_bias'] for r in v)
    rodadas.append(dict(rodada='R'+str(i),run=run,cenarios=len(R),iniciadas=sum(r['kind']=='runtime_result' for r in R),validas=sum(r['valid'] for r in R),integral=sum(r['integral'] for r in R),adocao_prevista=len(g),adocao_valida=len(v),coincidentes=sum(r['candidate']==r['nominal_bias'] for r in v)))
assert sum(r['validas'] for r in rodadas)==124 and [r['adocao_valida'] for r in rodadas]==[11,12,13,12,12,12]
tabela('rodadas',rodadas)
t=p/'mediana'
M=ler(t/'comparacao_mediana_simples.json')['cases']
F={r['case_id']:r for r in ler(t/'frozen_matrix_r2_audit.json')['cases']}
linhas=[]
for a in M:
    f=F[a['case_id']]
    assert a['auto_did_persist']==f['persisted']
    linha={k:a[k] for k in ['case_id','raw_acquisition_inputs_used','raw_median_candidate_ms','auto_frozen_ms','auto_fine_n','auto_did_persist','auto_holdout_reason','fine_mean_candidate_ms','fine_median_candidate_ms']}
    linha.update(accepted_estimation_samples=f['accepted_estimation_samples'],expected_outcome=f['expected_outcome'])
    linhas.append(linha)
pares=[r for r in linhas if r['raw_median_candidate_ms'] is not None]
validas=[r for r in pares if r['auto_fine_n']==32]
assert len(linhas)==12 and len(pares)==11 and len(validas)==10
assert all(abs(r['raw_median_candidate_ms']-r['auto_frozen_ms'])<1e-6 for r in pares)
assert all(abs(r['fine_mean_candidate_ms']-r['fine_median_candidate_ms'])<1e-6 for r in validas)
assert sorted(r['accepted_estimation_samples'] for r in validas)==4*[38]+6*[50]
assert sum(r['auto_did_persist'] for r in validas)==7
tabela('mediana',linhas)
estimadores=[]
for r in ler(p/'sensibilidade/resultados.json')['cases']:
    v={k:r[k] for k in ('id','bias_ms','shift')}
    v['outliers_ms']=json.dumps(r['outliers_ms'])
    for metodo in ('mean','median'):
        for k,dado in r[metodo].items():v[metodo+'_'+k]=dado
    estimadores.append(v)
tabela('estimadores',estimadores)
web=[]
for r in ler(s/'web_resultados.json')['pairs']:
    v={k:r[k] for k in ('delay','pulso_offset','autosync_offset')}
    for metodo in ('pulso','autosync'):
        for k,dado in r[metodo].items():v[metodo+'_'+k]=dado
    web.append(v)
tabela('navegador',web)
orig.write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print(f'{len(M)} partidas na comparação das medianas, {len(estimadores)} cenários de sensibilidade e {len(web)} pares no navegador.')
