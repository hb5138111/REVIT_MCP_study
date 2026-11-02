"""Bounded, resumable read-only KB review. Captured text is not called reviewed
until the reader explicitly acknowledges the displayed chunk. No KB mutation."""
import argparse, hashlib, json, subprocess, sys
from pathlib import Path
sys.stdout.reconfigure(encoding='utf-8')

root = Path(__file__).resolve().parents[1]
kb = root / 'resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB'
head = subprocess.run(['git', '-C', str(kb), 'rev-parse', 'HEAD'], capture_output=True, text=True, check=True).stdout.strip()
parser = argparse.ArgumentParser()
parser.add_argument('action', choices=['prepare', 'next', 'show', 'ack', 'status'])
parser.add_argument('--chunk', type=int)
parser.add_argument('--characters', type=int, default=18000)
parser.add_argument('--out', help='Receipt folder; defaults to one per KB commit under test-artifacts/.')
a = parser.parse_args()
out = Path(a.out) if a.out else root / f'test-artifacts/architect-kb-review/{head[:12]}'
manifest = out / 'reading-manifest.json'
def save(m): manifest.write_text(json.dumps(m, ensure_ascii=False, indent=2), encoding='utf-8')
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest().upper()
if a.action == 'prepare':
    if manifest.exists(): raise SystemExit('Existing read receipt retained; use next/status.')
    out.mkdir(parents=True, exist_ok=True)
    priorities = ['建築顧問方法論', '設計軟體與工具', '建築施工與材料', '專案管理', '公共工程', '專業複委託', '建築設計與規劃', '建築法規', '建築性能', '建築執照', '室內裝修', '經營管理']
    files = list((kb / 'raw').rglob('*.md'))
    def order(p):
        rel = p.relative_to(kb / 'raw'); category = rel.parts[0]
        return (priorities.index(category) if category in priorities else -1,
                0 if p.name.lower() == 'index.md' else 1 if p.name.lower() == 'domain.md' else 2 if p.name == 'SKILL.md' else 3, str(rel))
    files.sort(key=order)
    m = {'Source': 'https://github.com/hb5138111/HJPLUS_Taiwan_Architect_KB',
         'PinnedCommit': head, 'License': 'CC-BY-SA-4.0',
         'Files': [{'Path': str(p.relative_to(kb)).replace('\\', '/'), 'Sha256': sha(p), 'Characters': len(p.read_text(encoding='utf-8-sig')), 'ReviewedThrough': 0} for p in files],
         'CursorFile': 0, 'CursorOffset': 0, 'Chunks': []}
    save(m)
else: m = json.loads(manifest.read_text(encoding='utf-8'))
if a.action == 'next':
    if m['Chunks'] and not m['Chunks'][-1]['Acknowledged']: raise SystemExit('Acknowledge displayed chunk first.')
    budget = a.characters; pieces = []; spans = []; i = m['CursorFile']; offset = m['CursorOffset']
    while i < len(m['Files']) and budget > 300:
        f = m['Files'][i]; p = kb / f['Path']
        if sha(p) != f['Sha256']: raise SystemExit('KB changed during review; do not silently mix versions.')
        source = p.read_text(encoding='utf-8-sig'); count = min(len(source) - offset, budget - 200)
        pieces.append(f"\nFILE {i+1}/{len(m['Files'])} {f['Path']} CHARS {offset}..{offset+count}/{len(source)}\n" + source[offset:offset+count])
        spans.append({'File': i, 'Start': offset, 'End': offset+count}); budget -= count + 200
        offset += count
        if offset == len(source): i += 1; offset = 0
    if not spans: print('COMPLETE'); raise SystemExit(0)
    chunk = {'Id': len(m['Chunks'])+1, 'Spans': spans, 'NextFile': i, 'NextOffset': offset, 'Acknowledged': False}
    m['Chunks'].append(chunk); save(m)
    print(f"CHUNK {chunk['Id']} (full text; acknowledge only after reviewing)")
    print(''.join(pieces))
elif a.action == 'show':
    c = m['Chunks'][-1]; print(f"CHUNK {c['Id']} (full text; acknowledge only after reviewing)")
    for span in c['Spans']:
        f = m['Files'][span['File']]; p = kb / f['Path']
        if sha(p) != f['Sha256']: raise SystemExit('KB changed during review.')
        source = p.read_text(encoding='utf-8-sig')
        print(f"\nFILE {span['File']+1}/{len(m['Files'])} {f['Path']} CHARS {span['Start']}..{span['End']}/{len(source)}\n" + source[span['Start']:span['End']])
elif a.action == 'ack':
    c = m['Chunks'][-1]
    if c['Id'] != a.chunk or c['Acknowledged']: raise SystemExit('Unexpected chunk acknowledgement.')
    for s in c['Spans']:
        if m['Files'][s['File']]['ReviewedThrough'] != s['Start']: raise SystemExit('Gap in reviewed text.')
        m['Files'][s['File']]['ReviewedThrough'] = s['End']
    c['Acknowledged'] = True; m['CursorFile'] = c['NextFile']; m['CursorOffset'] = c['NextOffset']; save(m)
if a.action in ['prepare', 'ack', 'status']:
    print(json.dumps({'Files': len(m['Files']), 'FullyReviewed': sum(f['ReviewedThrough'] == f['Characters'] for f in m['Files']),
                      'ReviewedCharacters': sum(f['ReviewedThrough'] for f in m['Files']), 'TotalCharacters': sum(f['Characters'] for f in m['Files']),
                      'ChunksAcknowledged': sum(c['Acknowledged'] for c in m['Chunks']), 'Complete': all(f['ReviewedThrough'] == f['Characters'] for f in m['Files'])}, ensure_ascii=False))
