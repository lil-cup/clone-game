"""Автономный отчёт по копиям кампании."""
import csv
from html import escape
from select_pilot import BANDS


def art(card,palette):
    rows = card["map"]
    pixels = "".join(f'<rect x="{x}" y="{y}" width="1" height="1" fill="#{palette[c]}"/>'
                     for y,row in enumerate(rows) for x,c in enumerate(row) if c!=".")
    return f'<svg viewBox="0 0 {len(rows[0])} {len(rows)}" shape-rendering="crispEdges">{pixels}</svg>'


def guns(layout,palette):
    def item(g):
        return "?" if g["hide"] else f'<i style="background:#{palette[g["color"]]}"></i>{g["ammo"]}'
    return '<div class="guns">'+''.join('<div>'+''.join('<span>'+item(g)+'</span>' for g in col[:5])+'</div>'
                                        for col in layout["columns"])+'</div>'


def number(x):
    return "—" if x is None else f"{x:.2f}".replace(".",",")


def report(folder,results,palette):
    quick = results[0]["screen_only"]
    title = "Быстрая проверка" if quick else "Проверка и подбор"
    output = ['''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Проверка кампании · Panda Ball</title><style>
body{background:#edf1f7;color:#17233c;font:16px/1.5 system-ui;margin:auto;max-width:970px;padding:22px}
article{background:white;border-radius:20px;margin:18px 0;padding:20px}h1,h2{margin:4px 0}
small,summary{color:#53627d}summary,button{cursor:pointer}button{border:0;background:#2245ac;color:white;border-radius:12px;padding:12px}
svg{background:#383958;border-radius:14px;width:100%;height:185px;display:block;margin-top:8px}
.pair{display:grid;grid-template-columns:1fr 1fr;gap:12px}.guns{display:flex;gap:5px;flex-wrap:wrap}
span{display:block;padding:3px;background:#edf1f7;margin:3px 0;border-radius:5px;font-size:13px}
i{border:1px solid #bbb;display:inline-block;width:11px;height:11px;border-radius:50%;margin-right:3px}
table{width:100%;border-collapse:collapse;font-size:14px}td,th{padding:7px;text-align:right;border-bottom:1px solid #e6e9f2}
td:first-child,th:first-child{text-align:left}.scroll{overflow:auto}.warn{color:#a24a00}.ok{color:#087564}
</style><body><small>PANDA BALL　 /　 13.0　 /　 КОПИИ КАМПАНИИ</small>''']
    output.append(f'<h1>{title} · №{results[0]["level"]}–{results[-1]["level"]}</h1>')
    output.append('<p>Кампания сохранена. Доли побед относятся к ботам. Лимит времени наблюдения оставляет партию незавершённой.</p>')
    output.append('<p>'+('Предварительные значения по одному темпу и пяти попыткам каждого вида спама. Подбор отключён.' if quick else
                          'Основная серия на очередь включает 5 темпов и по 20 попыток каждого вида спама. Контроль выбранной версии использует другие 5 темпов и по 50 попыток.')+'</p>')
    output.append('''<button onclick="for(const c of document.querySelectorAll('article.okay'))c.hidden=!c.hidden">Показать или скрыть карты без замечаний</button>''')
    series = [("before","Было"),("after","Выбрано")]
    if "control_before" in results[0]:
        output[0] = output[0].replace("13.0","13.1")
        series.extend([("control_before","Контроль до"), ("final","Контроль после")])
        output.append('<article><h2>Сложность по уровням</h2><p>Серый пунктир — исходные очереди. Синий — выбранные. Зелёная полоса — допуск D.</p>')
        def points(field, reverse=False):
            coords = []
            for i, r in enumerate(results):
                v = r["source"]["goal"][field] if field.startswith("d_") else r[field]["stats"]["d"]
                if v is None:
                    return ""
                coords.append(f"{45+i*90},{175-8*v}")
            return " ".join(coords[::-1] if reverse else coords)
        output.append(f'''<svg viewBox="0 0 900 212" style="background:#f5f8fc;height:auto" role="img" aria-label="Основная серия D по десяти уровням">
<polygon points="{points('d_max')} {points('d_min', True)}" fill="#bcead7"/>
<polyline points="{points('before')}" stroke="#69758a" stroke-dasharray="7 5" stroke-width="3" fill="none"/>
<polyline points="{points('after')}" stroke="#2245ac" stroke-width="4" fill="none"/>''')
        for i,r in enumerate(results):
            output.append(f'<text x="{45+90*i}" y="202" text-anchor="middle">{r["level"]}</text>')
        output.append('</svg></article>')
        output.append('<div class="scroll"><table><tr><th>Уровень</th><th>Цель D</th><th>Было</th><th>Выбрано</th><th>Контроль до</th><th>Контроль после</th></tr>')
        for r in results:
            g = r["source"]["goal"]
            output.append(f'<tr><td>{r["level"]} · {escape(r["source"]["name"])}</td><td>{number(g["d_target"])} ± 3</td>')
            for key, _ in series:
                v = r[key]["stats"]["d"]
                style = "ok" if v is not None and g["d_min"]<=v<=g["d_max"] else "warn"
                output.append(f'<td class="{style}">{number(v)}</td>')
            output.append('</tr>')
        output.append('</table></div><p>Зелёный цвет обозначает попадание в диапазон D. Уровни 1–3 сохраняют учебные очереди. До №20 для спама нет целевого процента.</p>')
    else:
        series.append(("final","Контроль"))
    rows = []
    for r in results:
        c,n = r["candidate"],r["level"]
        g = c["goal"]
        band = "учебный участок" if n<20 else "%d–%d%%"%BANDS[g["tier"]]
        reasons = ", ".join(r["reasons"])
        state = "warn" if reasons else "ok"
        output.append(f'''<article class="{"review" if reasons else "okay"}"><small>№{n} · {g["tier"]} · {escape(c["plan"]["lesson"])}</small>
<h2>{escape(c["name"])}</h2><b class="{state}">{r["action"]} · {escape(reasons) or "без замечаний по замеру"}</b>
<p>Цель D {g["d_target"]} ({g["d_min"]}–{g["d_max"]}) · спам {band} · проверено изменений {r["tried"]}</p>
<div class="pair"><div>Было{art(r["source"],palette)}</div><div>Выбрано{art(c,palette)}</div></div>
<div class="scroll"><table><tr><th>Серия</th><th>D</th><th>Спам</th><th>Адаптивный</th><th>План</th><th>Лимит спама</th></tr>''')
        for key,label in series:
            rec = r[key]
            if not rec or (quick and key=="before"): continue
            for k,stats in enumerate([rec["stats"],*rec["slots"]]):
                rows.append(dict(level=n,name=c["name"],series=key,layout=k,target=g["d_target"],
                                 low=g["d_min"],high=g["d_max"],action=r["action"],review=reasons,**stats))
                if not k:
                    output.append(f'''<tr><td>{label}</td><td>{number(stats["d"])}</td><td>{stats["spam"]:.1f}%</td>
<td>{stats["adaptive"]:.1f}%</td><td>{stats["planned"]-stats["lost"]}/{stats["planned"]}</td>
<td>{stats["spam_limit"]}/{stats["spam_runs"]}</td></tr>''')
        output.append('</table></div><details><summary>Расстановки и первые пять рядов</summary>')
        for k,layout in enumerate(c["layouts"]):
            a,b = (r[tag]["slots"][k] for tag in ("before","after"))
            output.append(f'''<p>Вариант {k+1} · D {number(a["d"])} → {number(b["d"])} · спам {a["spam"]:.1f}% → {b["spam"]:.1f}%</p>
<div class="pair">{guns(r["source"]["layouts"][k],palette)}{guns(layout,palette)}</div>''')
        if "indices" in r:
            values = r["indices"]
            output.append(f'<p>Индекс I · цель {c["plan"]["index"]} · {number(values["source"]["value"])} → {number(values["candidate"]["value"])}</p>')
        output.append('</details><small>Похожие начала в кампании · '+(', '.join(map(str,r["repeats"])) or 'нет')+'</small></article>')
    (folder/"report.html").write_text("".join(output)+"</body></html>",encoding="utf-8")
    with (folder/"metrics.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer = csv.DictWriter(stream,fieldnames=list(dict.fromkeys(k for row in rows for k in row)),lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
