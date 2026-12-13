# session-speed: read-only speed report for one Claude Code session (lead + helpers).
# usage: python3 -I - "<title words or path to session .jsonl>"
# shipped (arc-speed.md § 1): python session_speed.py [--expect <tsv>] [<title words | path to session .jsonl>]
#   sections A-H are the owner's validated script, copied verbatim; I. MODELS is the one addition.
import sys, json, glob, os, time, collections, statistics
import re
from datetime import datetime
NL = chr(10); H = 3600.0
SKIP = ('{"type":"api-request-blob"', '{"type":"data-flow-records"')
ASKS = {'AskUserQuestion', 'ExitPlanMode'}
WRITERS = {'Edit', 'Write', 'NotebookEdit', 'MultiEdit'}
def ts(s):
    try: return datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp()
    except Exception: return None
def loc(x): return datetime.fromtimestamp(x).strftime('%m-%d %H:%M')
def union(iv):
    out = []
    for s, e in sorted((i[0], i[1]) for i in iv if i[1] > i[0]):
        if out and s <= out[-1][1]: out[-1][1] = max(out[-1][1], e)
        else: out.append([s, e])
    return out
def total(iv): return sum(e - s for s, e in iv)
def gaps(u, a, b):
    g, cur = [], a
    for s, e in u:
        if s > cur: g.append((cur, s))
        cur = max(cur, e)
    if b > cur: g.append((cur, b))
    return g
def find_session(arg):
    if arg and os.path.isfile(arg): return arg
    root = os.path.join(os.path.expanduser('~'), '.claude', 'projects')
    cands = [p for p in glob.glob(os.path.join(root, '*', '*.jsonl')) if time.time() - os.path.getmtime(p) < 7 * 86400]
    cands.sort(key=os.path.getmtime, reverse=True)
    want = (arg or '').lower()
    for p in cands:
        with open(p, 'r', encoding='utf-8', errors='replace') as f:
            for line in f:
                if line.startswith(('{"type":"ai-title"', '{"type":"custom-title"')) and want and want in line.lower(): return p
    return cands[0] if cands and not want else None
class T:
    def __init__(self, path):
        self.first = self.last = None; self.req = {}; self.msg = {}; self.tool = {}; self.bg = {}; self.bgend = {}
        self.typed = []; self.turns = []; self.compacts = 0; self.errors = 0; self.lines = []; self.files = set()
        self.shell = 0; self.commits = 0; self.modes = collections.Counter(); self.titles = []; self.cwds = collections.Counter(); self.version = None
        prev = None; origin_seen = False
        with open(path, 'r', encoding='utf-8', errors='replace') as f:
            for line in f:
                if line.startswith(SKIP): continue
                try: o = json.loads(line)
                except Exception: continue
                t = o.get('type')
                if t == 'ai-title': self.titles.append(o.get('aiTitle')); continue
                if t == 'custom-title': self.titles.append(o.get('customTitle')); continue
                x = ts(o['timestamp']) if o.get('timestamp') else None
                if x is None: continue
                self.first = x if self.first is None else min(self.first, x); self.last = x if self.last is None else max(self.last, x)
                if o.get('cwd'): self.cwds[o['cwd']] += 1
                if o.get('version'): self.version = o['version']
                if t == 'api-request': self.req[o.get('id')] = x
                elif t == 'attachment':
                    text = str((o.get('attachment') or {}).get('prompt') or ''); k = text.find('<task-id>')
                    if k >= 0: self.bgend.setdefault(text[k + 9:text.find('</task-id>', k)], x)
                elif t == 'assistant':
                    m = o.get('message') or {}
                    if m.get('model') == '<synthetic>': self.errors += 1; continue
                    mid = m.get('id') or o.get('uuid'); r = self.msg.get(mid)
                    if r is None: r = self.msg[mid] = dict(s=self.req.get(o.get('requestRef')) or prev or x, e=x, out=0, think=0, model=m.get('model'))
                    r['e'] = max(r['e'], x); u = m.get('usage') or {}
                    r['out'] = max(r['out'], u.get('output_tokens') or 0)
                    r['think'] = max(r['think'], (u.get('output_tokens_details') or {}).get('thinking_tokens') or 0)
                    for b in m.get('content') or []:
                        if isinstance(b, dict) and b.get('type') == 'tool_use':
                            i = b.get('input') or {}; n = b.get('name')
                            pv = ' '.join(str(i.get('command') or i.get('description') or i.get('file_path') or '').split())[:64]
                            self.tool[b['id']] = dict(n=n, s=x, e=None, pv=pv, bg=bool(i.get('run_in_background')))
                            if n == 'TaskStop' and i.get('task_id'): self.bgend.setdefault(i['task_id'], x)
                            if n in WRITERS:
                                txt = i.get('content') if n == 'Write' else (i.get('new_string') or i.get('new_source') or '')
                                self.lines.append((x, (txt or '').count(NL) + 1)); self.files.add(i.get('file_path'))
                            if n in ('Bash', 'PowerShell'):
                                self.shell += 1
                                if 'git commit' in str(i.get('command')): self.commits += 1
                elif t == 'user':
                    prev = x
                    if o.get('permissionMode'): self.modes[o['permissionMode']] += 1
                    og = o.get('origin'); kind = og.get('kind') if isinstance(og, dict) else None
                    origin_seen = origin_seen or bool(kind)
                    c = (o.get('message') or {}).get('content'); res = False
                    text = c if isinstance(c, str) else ' '.join(b.get('text', '') for b in (c or []) if isinstance(b, dict) and b.get('type') == 'text')
                    if isinstance(c, list):
                        for b in c:
                            if isinstance(b, dict) and b.get('type') == 'tool_result':
                                res = True; tu = self.tool.get(b.get('tool_use_id'))
                                if tu:
                                    tu['e'] = x; r = o.get('toolUseResult')
                                    if isinstance(r, dict) and r.get('backgroundTaskId'): self.bg[r['backgroundTaskId']] = x
                    k = text.find('<task-id>')
                    if k >= 0: self.bgend.setdefault(text[k + 9:text.find('</task-id>', k)], x)
                    elif kind == 'human' or (not origin_seen and not res and not o.get('isMeta') and text and not text.lstrip().startswith('<')):
                        self.typed.append((x, ' '.join(text.split())[:90]))
                elif t == 'system':
                    st = o.get('subtype')
                    if st == 'turn_duration': self.turns.append(o.get('durationMs') or 0)
                    elif st == 'compact_boundary': self.compacts += 1
                    elif st == 'api_error': self.errors += 1
        self.gen = [(r['s'], r['e']) for r in self.msg.values()]
        self.fg = [(t['s'], t['e']) for t in self.tool.values() if t['e'] and t['n'] not in ASKS]
        self.ask = [(t['s'], t['e']) for t in self.tool.values() if t['e'] and t['n'] in ASKS]
        self.matched = sum(1 for k in self.bg if k in self.bgend)
        self.jobs = [(s, self.bgend[k] if k in self.bgend else min(self.last, s + 1200)) for k, s in self.bg.items()]
        self.work = union(self.gen + self.fg)
ARGS = sys.argv[1:]; EXPECT = None
if '--expect' in ARGS:
    k = ARGS.index('--expect'); EXPECT = ARGS[k + 1] if k + 1 < len(ARGS) else ''; del ARGS[k:k + 2]
ARG = ' '.join(ARGS)
for _s in (sys.stdout, sys.stderr):  # the same bytes on every OS: utf-8, LF line ends
    if hasattr(_s, 'reconfigure'): _s.reconfigure(encoding='utf-8', errors='replace', newline=NL)
path = find_session(ARG)
if not path: sys.exit('session-speed: no session matched ' + ARG)
M = T(path); subs = [s for s in (T(p) for p in sorted(glob.glob(path[:-6] + '/**/agent-*.jsonl', recursive=True))) if s.first is not None]
ALL = [M] + subs; a = M.first; b = max(t.last for t in ALL); wall = b - a
pct = lambda x: '%4.1f%%' % (100.0 * x / wall)
work = union([i for t in ALL for i in t.work]); jobs = union([i for t in ALL for i in t.jobs]); ask = union(M.ask)
w_or_j = union(work + jobs); w_j_a = union(w_or_j + ask); idle = gaps(w_j_a, a, b)
typed_at = [x for x, _ in M.typed]
idle_you = sum(e - s for s, e in idle if any(e - 2 <= x <= e + 30 for x in typed_at)); idle_all = total(idle)
out_l = sum(r['out'] for r in M.msg.values()); out_h = sum(r['out'] for s in subs for r in s.msg.values()); out = out_l + out_h
think = sum(r['think'] for t in ALL for r in t.msg.values())
gen_l = total(union(M.gen)); gen_h = sum(total(union(s.gen)) for s in subs)
print('SESSION:', (M.titles[-1] if M.titles else '?'), '| file', os.path.basename(path), '| claude', M.version, '| folders', ', '.join(os.path.basename(k) for k, _ in M.cwds.most_common(3)))
print('span %s -> %s = %.1f h | permission modes: %s' % (loc(a), loc(b), wall / H, dict(M.modes) or 'not recorded'))
print('A. TIME  agents working %.1f h %s | only detached jobs running %.1f h %s | waiting on a question to you %.1f h %s | idle until you typed %.1f h %s | idle, nothing queued %.1f h %s' % (
    total(work) / H, pct(total(work)), (total(w_or_j) - total(work)) / H, pct(total(w_or_j) - total(work)), (total(w_j_a) - total(w_or_j)) / H, pct(total(w_j_a) - total(w_or_j)), idle_you / H, pct(idle_you), (idle_all - idle_you) / H, pct(idle_all - idle_you)))
print('   lead: thinking/writing %.1f h, in tool calls %.1f h | helpers working (any) %.1f h' % (gen_l / H, total(union(M.fg)) / H, total(union([i for s in subs for i in s.work])) / H))
bym = collections.Counter()
for t in ALL:
    for r in t.msg.values(): bym[r['model']] += r['out']
print('B. SPEED  output tokens %s (lead %s, helpers %s; thinking %.0f%%) | %s per wall hour | %s per working hour | stream %.0f tok/s lead, %.0f helpers' % (
    format(out, ','), format(out_l, ','), format(out_h, ','), 100.0 * think / max(1, out), format(int(out / (wall / H)), ','), format(int(out / max(1e-9, total(work) / H)), ','), out_l / max(1, gen_l), out_h / max(1, gen_h)))
print('   by model:', ', '.join('%s %.0f%%' % (k, 100.0 * v / max(1, out)) for k, v in bym.most_common()))
nl = sum(n for t in ALL for _, n in t.lines); ne = sum(len(t.lines) for t in ALL); files = set().union(*[t.files for t in ALL])
print('C. VOLUME  %s lines written in %d edits across %d files (lead %d edits, helpers %d) | %.0f lines per wall hour | %d shell commands | %d commit commands' % (
    format(nl, ','), ne, len(files), len(M.lines), ne - len(M.lines), nl / (wall / H), sum(t.shell for t in ALL), sum(t.commits for t in ALL)))
ev = sorted([(s.first, 1) for s in subs] + [(s.last, -1) for s in subs]); lvl = 0; cur = a; dist = collections.Counter(); peak = 0
for x, d in ev:
    dist[lvl] += max(0, x - cur); cur = max(cur, x); lvl += d; peak = max(peak, lvl)
dist[lvl] += max(0, b - cur); band = lambda lo, hi: sum(v for k, v in dist.items() if lo <= k <= hi)
durs = sorted((s.last - s.first) / 60 for s in subs) or [0]
print('D. PARALLEL  %d helpers launched | alive at once: mean %.2f, peak %d | wall time with 0 helpers %s, 1 %s, 2-3 %s, 4+ %s | helper run median %.0f min, longest %.0f | lead wrote %.0f%% of output' % (
    len(subs), sum(k * v for k, v in dist.items()) / wall, peak, pct(band(0, 0)), pct(band(1, 1)), pct(band(2, 3)), pct(band(4, 999)), statistics.median(durs), durs[-1], 100.0 * out_l / max(1, out)))
print('E. YOU  %d typed prompts, %d questions put to you | turns %d (median %.0f s, p90 %.0f s) | compactions %d | API errors %d' % (
    len(M.typed), len(M.ask), len(M.turns), statistics.median(M.turns or [0]) / 1000, sorted(M.turns or [0])[int(0.9 * (len(M.turns or [0]) - 1))] / 1000, M.compacts, sum(t.errors for t in ALL)))
big = sorted([g for g in idle if g[1] - g[0] >= 300], key=lambda g: g[0] - g[1])
print('F. STALLS (no agent, no job, >= 5 min): %d gaps, %.1f h' % (len(big), sum(e - s for s, e in big) / H))
for s, e in big[:8]: print('   %s  %4.0f min  %s' % (loc(s), (e - s) / 60, 'ended when you typed' if any(e - 2 <= x <= e + 30 for x in typed_at) else 'resumed without you'))
waits = sorted([(t['e'] - t['s'], t['n'], t['pv']) for tt in ALL for t in tt.tool.values() if t['e'] and not t['bg']], reverse=True)
print('G. LONGEST FOREGROUND WAITS:', ' ; '.join('%.0f min %s [%s]' % (d / 60, n, pv[:40]) for d, n, pv in waits[:5]))
slow = [d for d, n, pv in waits if n in ('Edit', 'Write', 'Read', 'Grep', 'Glob') and d > 20]
nb = sum(len(t.bg) for t in ALL)
print('   instant tools slower than 20 s (approval/hook waits): %d calls, %.1f min | detached jobs: %d (%d with a recorded end), %.1f h of job time' % (len(slow), sum(slow) / 60, nb, sum(t.matched for t in ALL), sum(total(t.jobs) for t in ALL) / H))
tok = [(r['e'], r['out']) for t in ALL for r in t.msg.values()]; lin = [x for t in ALL for x in t.lines]
print('H. LAST 6 HOURS, per 30 min: tokens(k)/lines/working-min')
h0 = max(a, b - 6 * H); row = []
while h0 < b:
    h1 = h0 + 1800
    row.append('%s %dk/%d/%d' % (loc(h0)[6:], sum(o for x, o in tok if h0 <= x < h1) / 1000, sum(n for x, n in lin if h0 <= x < h1), sum(max(0, min(e, h1) - max(s, h0)) for s, e in work) / 60))
    h0 = h1
print('   ' + ' | '.join(row))
# I. MODELS (arc-speed.md § 1, the one addition) — each helper's model against the model `route` named
# for its card. A helper's ID is the first T-<n> in its first user prompt; its model is the model of its
# first assistant message. Reads the same files again; writes nothing.
def first_id_model(p):
    hid = mdl = None; prompted = False
    with open(p, 'r', encoding='utf-8', errors='replace') as f:
        for line in f:
            if line.startswith(SKIP): continue
            try: o = json.loads(line)
            except Exception: continue
            t = o.get('type'); m = o.get('message') or {}
            if t == 'user' and not prompted:
                c = m.get('content'); prompted = True
                text = c if isinstance(c, str) else ' '.join(b.get('text', '') for b in (c or []) if isinstance(b, dict) and b.get('type') == 'text')
                g = re.search(r'T-[0-9]+', text); hid = g.group(0) if g else None
            elif t == 'assistant' and mdl is None and m.get('model') and m.get('model') != '<synthetic>':
                mdl = m['model']
            if prompted and mdl: break
    return hid, mdl, T(p).first
def family(mdl):
    for w in ('fable', 'opus', 'sonnet', 'haiku'):
        if w in (mdl or '').lower(): return w
    return mdl or '?'
if EXPECT is None:
    print('I. MODELS  route check skipped — no --expect file')
else:
    want = {}
    with open(EXPECT, 'r', encoding='utf-8', errors='replace') as f:
        for line in f:
            p = line.rstrip('\r\n').split('\t')
            if len(p) >= 2 and p[0] and p[1].strip(): want[p[0]] = p[1].strip()
    hs = sorted((x for x in (first_id_model(p) for p in sorted(glob.glob(path[:-6] + '/**/agent-*.jsonl', recursive=True))) if x[2] is not None), key=lambda x: x[2])
    checked = [(h, m) for h, m, _ in hs if h and h in want]
    bad = ['%s %s (route: %s)' % (h, family(m), want[h]) for h, m in checked if want[h].lower() not in (m or '').lower()]
    if bad:
        print('I. MODELS  %d of %d helpers ran on a model route did not name: %s%s' % (len(bad), len(checked), ' · '.join(bad[:8]), ' · … (+%d more)' % (len(bad) - 8) if len(bad) > 8 else ''))
    else:
        print('I. MODELS  every helper ran on the model route named (%d checked)' % len(checked))
