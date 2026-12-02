'use strict';
const today = '2026-12-02';
const board = document.querySelector('.board');
const dialog = document.querySelector('dialog');
const form = document.getElementById('sheet-form');
const pages = ['Home','Progress','Vault','Settings'];
const views = [{page:'Home', date:today, progress:'History', supplies:'Vials', range:'1M'}];
const icons = {
  Home:'M3 10 12 3l9 7 M5 9.5v11h5v-7h4v7h5v-11',
  Progress:'M3 19.5h18 M5 15l4-5 4 2 6-7 M16 5h3v3',
  Vault:'M3 8h18v12H3z M2 4h20v4H2z M9 12h6',
  Settings:'M3 6h5m4 0h9M3 12h11m4 0h3M3 18h3m4 0h11 M8 6a2 2 0 1 0 4 0a2 2 0 1 0-4 0 M14 12a2 2 0 1 0 4 0a2 2 0 1 0-4 0 M6 18a2 2 0 1 0 4 0a2 2 0 1 0-4 0',
  check:'M4.5 12l5 5 10-11', time:'M12 3a9 9 0 1 0 .1 0 M12 7v5l3.5 2',
  pin:'M12 21s7-7 7-12a7 7 0 0 0-14 0c0 5 7 12 7 12z M12 7a2 2 0 1 0 .1 0',
  chevron:'M9 5l6 7-6 7', plus:'M12 4v16 M4 12h16', note:'M5 3h14v17H5z M8 8h8M8 12h8M8 16h5',
  signal:'M3 19v-2 M8 19v-6 M13 19V9 M18 19V5'
};
const startRecords = [
  {id:'prev-1',name:'Semaglutide',date:'2026-11-25',time:'20:12',site:'Left thigh',note:''},
  {id:'prev-2',name:'Semaglutide',date:'2026-11-18',time:'20:06',site:'Abdomen',note:''}
];
const initial = {
  records:startRecords, notes:[{id:'note1',date:'2026-11-25',text:'Ask about my next appointment.'}],
  stock:[
    {id:'v1',name:'Semaglutide',kind:'Vials',state:'Not mixed',amount:2,date:'2026-12-01'},
    {id:'v2',name:'Custom peptide',kind:'Vials',state:'Mixed',amount:1,date:'2026-11-28'},
    {id:'b1',name:'Bac water',kind:'Bac water',state:'Unopened',amount:1,date:'2026-12-01'}
  ],
  weightVisible:true,reducedMotion:false,weights:[
    ['2026-09-25',75.6],['2026-10-15',75.3],['2026-11-04',74.9],['2026-11-08',75.3],['2026-11-11',74.8],
    ['2026-11-15',75.1],['2026-11-18',74.7],['2026-11-21',75.0],['2026-11-25',74.6],['2026-11-27',74.9],['2026-11-30',74.7],['2026-12-02',74.8]
  ]
};
const storageKey='along-daybook-ui-preview-v1';
let data=structuredClone(initial);
try {const saved=JSON.parse(sessionStorage.getItem(storageKey)); if(saved?.stock && saved?.records && saved?.weights) data=saved;}catch{}
let sheet=null, animatedId='', returnFocus=null;
const esc=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const displayDate=(key,options={day:'numeric',month:'short'})=>new Date(key+'T12:00:00Z').toLocaleDateString('en-GB',{...options,timeZone:'UTC'});
const clock=t=>{const [h,m]=t.split(':').map(Number);return `${h%12||12}:${String(m).padStart(2,'0')} ${h<12?'am':'pm'}`};
const nowTime=()=>{const d=new Date();return `${String(d.getHours()).padStart(2,'0')}:${String(d.getMinutes()).padStart(2,'0')}`};
const uuid=()=>globalThis.crypto?.randomUUID?.()||String(Date.now())+'-'+Math.random().toString(36).slice(2);
const ico=(name,size=18)=>`<canvas aria-hidden="true" class="ico" data-icon="${name}" width="${size*3}" height="${size*3}" style="width:${size}px;height:${size}px"></canvas>`;
const action=(name,value='')=>`data-act="${name}" data-value="${esc(value)}"`;
const art=(name,extra='')=>`<span class="art ${name} ${extra}" aria-hidden="true"></span>`;
function paintIcons(root){
  for(const el of root.querySelectorAll('[data-icon]')){
    const ctx=el.getContext('2d'), scale=el.width/24;
    ctx.clearRect(0,0,el.width,el.height);ctx.save();ctx.scale(scale,scale);
    ctx.strokeStyle=getComputedStyle(el).color;ctx.lineWidth=1.7;ctx.lineCap='round';ctx.lineJoin='round';
    ctx.stroke(new Path2D(icons[el.dataset.icon]));ctx.restore();
  }
}
function persist(){try{sessionStorage.setItem(storageKey,JSON.stringify(data))}catch{}}
function notify(msg){document.querySelector('#announce').textContent=msg}
function section(title,right=''){return `<div class="section-head"><h2>${title}</h2>${right}</div>`}
function hero(title,sub,illustration){
  return `<header class="hero"><div><h1>${title}</h1><p>${sub}</p></div><div class="hero-art">${art(illustration)}</div></header>`;
}
function segment(options,chosen,act,label,cls='seg'){
  return `<div class="${cls}" role="group" aria-label="${label}">${options.map(x=>`<button ${action(act,x)} aria-pressed="${x===chosen}"><span>${x}</span></button>`).join('')}</div>`;
}
function row(act,id,icon,title,subtitle,tone=''){
  return `<button type="button" class="list-row" ${action(act,id)}><span class="glyph ${tone}">${ico(icon)}</span><span class="row-copy"><strong>${esc(title)}</strong><small>${esc(subtitle)}</small></span>${ico('chevron',15)}</button>`
}
function sortedRecords(){return [...data.records].sort((a,b)=>(b.date+b.time).localeCompare(a.date+a.time))}
function recordRow(r){return row('entry',r.id,'check',displayDate(r.date,{weekday:'short',day:'numeric',month:'short'}),r.name+' · '+clock(r.time))}
function week(date){
  const first=new Date('2026-11-30T12:00:00Z');
  return `<div class="week" role="group" aria-label="Select a day">${Array.from({length:7},(_,i)=>{
    const d=new Date(+first+i*86400000),key=d.toISOString().slice(0,10);
    return `<button ${action('day',key)} aria-label="${displayDate(key,{weekday:'long',day:'numeric',month:'long'})}" aria-pressed="${key===date}"><small>${displayDate(key,{weekday:'short'})}</small><b>${d.getUTCDate()}</b></button>`;
  }).join('')}</div>`;
}
function home(v){
  const chosen=v.date, rec=data.records.find(r=>r.date===chosen && r.id==='this-week');
  const last=sortedRecords().find(r=>r.date<chosen && r.site);
  const logButton=`<button class="primary" ${action('log')} aria-label="Log dose as taken">${ico('check',15)} Log dose</button>`;
  const editButton=`<button class="pill" ${action('entry',rec?.id)}>Edit entry</button>`;
  const card=chosen===today?`<div class="boxcard dose ${rec?'recorded':'today'}"><div class="kicker">${rec?ico('check',14):'<i></i>'} ${rec?'Recorded':'Scheduled'}</div><div class="card-main"><div><div class="dose-name">Semaglutide</div><div class="time">${rec?'Saved at '+clock(rec.time):'8:00 pm · Weekly'}</div></div>${rec?editButton:logButton}</div><button class="dose-foot" ${action('sites')}>${ico('pin',15)} ${last?'Last site · '+esc(last.site)+' · '+displayDate(last.date):'View site history'}<span class="end">${ico('chevron',13)}</span></button></div>`:`<div class="boxcard empty">No scheduled entries for ${displayDate(chosen,{weekday:'long'})}.</div>`;
  const history=sortedRecords().filter(r=>r.date<=chosen).slice(0,2);
  return hero(chosen===today?'Today':displayDate(chosen,{weekday:'long'}),displayDate(chosen,{weekday:'long',day:'numeric',month:'long'}),rec&&animatedId===rec.id?'stamp':'book')
    +week(chosen)+section('Schedule',`<span class="head-hint">${chosen===today?'1 entry':'0 entries'}</span>`)+card
    +section('Recent entries',`<button class="text-btn" ${action('history')}>View history</button>`)
    +`<div class="boxcard history-list">${history.map(recordRow).join('')||'<div class="empty">No entries yet.</div>'}</div>
       <button class="goto-supply" ${action('nav','Vault')}>${art('box')}<span class="row-copy"><strong>Open Vault</strong><small>Vials &amp; bac water</small></span>${ico('chevron',15)}</button>`;
}
function weightSeries(v){
  const end=data.weights[data.weights.length-1][0];
  const cutoff=Date.parse(end+'T12:00Z')-({'1W':6,'1M':29,'3M':89}[v.range])*86400000;
  return data.weights.filter(([d])=>Date.parse(d+'T12:00Z')>=cutoff);
}
function weight(v){
  const series=weightSeries(v),last=series.at(-1);
  return section('Weight trend',`<button class="text-btn" ${action('weight-add')}>Add weight</button>`)
   +`<div class="boxcard graph-card"><div class="metric"><div><div class="kicker">Latest entry</div><div class="display">${last[1].toFixed(1)} <span>kg</span></div></div><span class="head-hint">${displayDate(last[0])}</span></div><canvas class="chart" role="img" aria-label="${esc('Weight trend. '+series.length+' entries from '+displayDate(series[0][0])+' to '+displayDate(last[0])+'. Latest '+last[1]+' kilograms.')}"></canvas><div class="axis"><span>${displayDate(series[0][0])}</span><span>${displayDate(last[0])}</span></div>${segment(['1W','1M','3M'],v.range,'range','Weight range','ranges')}</div>`
   +section('Recent weights')+`<div class="boxcard">${series.slice(-3).reverse().map(([d,w])=>`<div class="list-row"><span class="glyph blue">${ico('Progress')}</span><span class="row-copy"><strong>${displayDate(d,{weekday:'short',day:'numeric',month:'short'})}</strong></span><b>${w.toFixed(1)} kg</b></div>`).join('')}</div>`;
}
function chart(el,v){
  if(!el||!el.clientWidth)return;
  const points=weightSeries(v),w=el.clientWidth,h=el.clientHeight,r=window.devicePixelRatio||1;
  el.width=w*r;el.height=h*r;const g=el.getContext('2d');g.scale(r,r);
  const vals=points.map(x=>x[1]),ds=points.map(x=>Date.parse(x[0]+'T12:00Z'));
  const lo=Math.min(...vals)-.18,hi=Math.max(...vals)+.18;
  const plotRight=w-34;
  const coords=vals.map((n,i)=>[6+(plotRight-6)*(ds[i]-ds[0])/Math.max(1,ds.at(-1)-ds[0]),h-6-(h-12)*(n-lo)/(hi-lo)]);
  for(const y of [.2,.5,.8].map(f=>f*h)){
    g.beginPath();g.strokeStyle='#d8d4c6';g.setLineDash([2,4]);g.moveTo(4,y);g.lineTo(plotRight,y);g.stroke();
    g.fillStyle='#51615a';g.font='11px -apple-system, sans-serif';g.textAlign='right';
    g.fillText((lo+(h-6-y)*(hi-lo)/(h-12)).toFixed(1),w,y+3);
  }
  g.setLineDash([]);
  const path=new Path2D();coords.forEach(([x,y],i)=>i?path.lineTo(x,y):path.moveTo(x,y));
  const fill=new Path2D(path);fill.lineTo(coords.at(-1)[0],h);fill.lineTo(coords[0][0],h);fill.closePath();const wash=g.createLinearGradient(0,0,0,h);wash.addColorStop(0,'rgba(32,63,159,.18)');wash.addColorStop(1,'rgba(32,63,159,.01)');g.fillStyle=wash;g.fill(fill);
  g.strokeStyle='#203f9f';g.lineWidth=2.2;g.lineJoin='round';g.stroke(path);
  coords.forEach(([x,y],i)=>{g.fillStyle=i===coords.length-1?'#203f9f':'#fffcf4';g.beginPath();g.arc(x,y,i===coords.length-1?4:2.6,0,Math.PI*2);g.fill();g.lineWidth=1.6;g.stroke()});
}
function progress(v){
  const opts=data.weightVisible?['History','Weight','Sites','Notes']:['History','Sites','Notes'];
  if(!opts.includes(v.progress))v.progress='History';
  let body;
  if(v.progress==='Weight')body=weight(v);
  if(v.progress==='History')body=section('Dose history')+`<div class="boxcard">${sortedRecords().map(recordRow).join('')}</div>`;
  if(v.progress==='Sites'){
    const used=sortedRecords().filter(r=>r.site),bySite=[...new Set(used.map(x=>x.site))];
    body=section('Recorded sites')+`<div class="boxcard">${bySite.map(name=>{const logs=used.filter(r=>r.site===name);return row('site',name,'pin',name,logs.length+' '+(logs.length===1?'entry':'entries')+' · Last recorded '+displayDate(logs[0].date),'peach')}).join('')||'<div class="empty">No recorded sites yet.</div>'}</div>`;
  }
  if(v.progress==='Notes'){
    const notes=[...data.notes.map(n=>({...n,type:'note'})),...data.records.filter(r=>r.note).map(r=>({id:r.id,date:r.date,text:r.note,type:'entry'}))].sort((a,b)=>b.date.localeCompare(a.date));
    body=section('Journal notes',`<button class="text-btn" ${action('note-new')}>Add note</button>`)+`<div class="boxcard">${notes.map(n=>row(n.type,n.id,'note',displayDate(n.date),n.text,'blue')).join('')||'<div class="empty">No notes yet.</div>'}</div>`;
  }
  return hero('Progress','Your dated records','graph')+segment(opts,v.progress,'progress','Progress section')+body;
}
function stockRow(s){
  const unit=s.kind==='Vials'?'vial':'bottle';
  return `<button type="button" class="stock" ${action('stock',s.id)}><span class="stock-num">${s.amount}<small>${unit}${s.amount===1?'':'s'}</small></span><span class="row-copy"><strong>${esc(s.name)}</strong><small>${esc(s.state)}</small><small>Last recorded ${displayDate(s.date)}</small></span>${ico('chevron',15)}</button>`;
}
function vault(v){
  const items=data.stock.filter(s=>s.kind===v.supplies&&s.amount>0),archived=data.stock.filter(s=>s.kind===v.supplies&&!s.amount);
  return hero('Vault','Your recorded supplies','box')+segment(['Vials','Bac water'],v.supplies,'supplies','Supply type')
   +section('On hand',`<button class="ghost" ${action('stock-add')}>+ Add supplies</button>`)
   +`<div class="boxcard">${items.map(stockRow).join('')||'<div class="empty">No supplies recorded in this section.</div>'}</div><p class="hint">Quantities reflect your last manual update.</p>
     <div class="boxcard">${row('used',v.supplies,'Vault','Used up',archived.length+' archived '+(archived.length===1?'record':'records'))}</div>`;
}
function settings(){
  return hero('Settings','Your journal preferences','stamp')+section('Preferences')+
  `<div class="boxcard"><label class="pref"><span class="row-copy"><strong>Weight in Progress</strong><small>Show weight records and trends</small></span><input type="checkbox" ${action('weight-pref')} ${data.weightVisible?'checked':''}></label><label class="pref"><span class="row-copy"><strong>Reduce motion</strong><small>Use a still save confirmation</small></span><input type="checkbox" ${action('motion-pref')} ${data.reducedMotion?'checked':''}></label></div>`
   +section('Sample journal')+`<p class="hint">This interactive preview uses fictional records. Edits stay in this browser tab.</p><button class="ghost" ${action('reset')}>Reset sample journal</button>`;
}
function render(){
  const focus=document.activeElement, previousFocus=focus?.closest('.phone')?{pane:focus.closest('.phone').dataset.pane,act:focus.dataset.act,value:focus.dataset.value}:null;
  document.body.classList.toggle('no-motion',data.reducedMotion);
  views.forEach((v,i)=>{
    let phone=board.children[i];
    if(!phone){phone=document.createElement('section');phone.className='phone';phone.dataset.pane=i;board.append(phone)}
    const previousPage=phone.dataset.page,scroll=phone.querySelector('.page')?.scrollTop||0;
    phone.dataset.page=v.page;phone.setAttribute('aria-label',v.page+' preview');
    const content=({Home:home,Progress:progress,Vault:vault,Settings:settings}[v.page])(v);
    const brand='<span class="brand"><i class="book-mark" aria-hidden="true"></i><span class="wordmark">Along</span><span class="brand-edition">Daybook</span></span>';
    phone.innerHTML=`<div class="app-top">${brand}<span class="sample">Sample journal</span></div>
      <section class="page" aria-label="${v.page}"><div class="page-content">${content}</div></section>
      <nav class="nav" aria-label="Along navigation"><div class="rail-brand">${brand}</div><div class="tab-items">${pages.map(p=>`<button ${action('nav',p)} ${p===v.page?'aria-current="page"':''}><span class="tab-glyph">${ico(p,22)}</span>${p}</button>`).join('')}</div><span class="rail-sample sample">Sample journal</span></nav>`;
    const page=phone.querySelector('.page');
    if(previousPage===v.page)page.scrollTop=scroll;
    else if(previousPage)page.querySelector('.page-content').classList.add('page-enter');
    paintIcons(phone);chart(phone.querySelector('.chart'),v);
    if(animatedId && v.page==='Home')phone.querySelector('.art.stamp')?.classList.add('stamp-pop');
  });
  if(previousFocus) focusAction(previousFocus);
}
function focusAction(f){
  if(!f||!f.act)return;const p=board.children[Number(f.pane)];const els=p?.querySelectorAll('[data-act]')||[];
  [...els].find(el=>el.dataset.act===f.act&&el.dataset.value===f.value)?.focus({preventScroll:true});
}
function field(label,key,control){return `<label class="field"><span>${label}</span>${control}</label>`}
function sheetOpen(pane,type,id='',focusSource=null){
  if(focusSource || !dialog.open) returnFocus=focusSource?{pane,act:focusSource.dataset.act,value:focusSource.dataset.value}:null;
  sheet={pane,type,id};const v=views[pane];let title,html='',submit='Save';
  if(type==='entry'){
    const r=data.records.find(r=>r.id===id);if(!r)return;
    title='Edit entry';html=`<p class="sheet-meta">${esc(r.name)} · ${displayDate(r.date,{weekday:'long',day:'numeric',month:'short'})}</p>`
    +field('Recorded time','time',`<input name="time" type="time" required value="${esc(r.time)}">`)
    +field('Recorded site','site',`<input name="site" maxlength="60" value="${esc(r.site)}" placeholder="Optional">`)
    +field('Note','note',`<textarea name="note" maxlength="300" rows="2" placeholder="Optional">${esc(r.note)}</textarea>`);
  }else if(type==='stock'||type==='stock-add'){
    const s=data.stock.find(x=>x.id===id),kind=s?.kind||v.supplies,states=kind==='Vials'?['Not mixed','Mixed']:['Unopened','Open'];
    title=s?'Update supplies':'Add supplies';
    html=`<p class="sheet-meta">${kind} · Manual inventory</p>`
     +field('Item name','name',`<input name="name" value="${esc(s?.name||(kind==='Bac water'?'Bac water':''))}" maxlength="60" required>`)
     +field('State','state',`<select name="state">${states.map(st=>`<option ${st===s?.state?'selected':''}>${st}</option>`).join('')}</select>`)
     +field(kind==='Vials'?'Number of vials':'Number of bottles','amount',`<input name="amount" type="number" inputmode="numeric" min="${s?0:1}" max="999" step="1" required value="${s?s.amount:1}">`)
     +(s?'<p class="hint">Recording zero moves this item to Used up.</p>':'');
  }else if(type==='used'){
    title='Used up';submit='';const list=data.stock.filter(x=>x.kind===id&&!x.amount);
    html=`<div class="boxcard">${list.map(s=>stockRow(s)).join('')||'<div class="empty">No used-up supplies recorded.</div>'}</div>`;
  }else if(type==='site'){
    title=id;submit='';html=section('Recorded entries')+`<div class="boxcard">${sortedRecords().filter(r=>r.site===id).map(recordRow).join('')}</div>`;
  }else if(type==='note'||type==='note-new'){
    title=type==='note'?'Edit note':'Add note';const n=data.notes.find(n=>n.id===id);
    html=field('Date','date',`<input type="date" name="date" value="${n?.date||today}" required max="${today}">`)
    +field('Note','text',`<textarea name="text" rows="3" required maxlength="300">${esc(n?.text)}</textarea>`);
  }else if(type==='weight-add'){
    title='Add weight';html=field('Date','date',`<input type="date" name="date" value="${today}" max="${today}" required>`)+field('Weight (kg)','weight','<input type="number" name="weight" inputmode="decimal" step=".1" min=".1" max="999" required>');
  }else if(type==='reset'){
    title='Reset sample journal?';html='<p class="sheet-meta">Your edits to this fictional journal will be cleared.</p>';submit='Reset';
  }
  document.getElementById('sheet-title').textContent=title;
  document.getElementById('sheet-body').innerHTML=html+(submit?`<div class="sheet-foot"><button type="button" class="pill" data-close>Cancel</button><button class="primary" type="submit">${submit}</button></div>`:'');
  paintIcons(dialog);if(!dialog.open)dialog.showModal();dialog.querySelector('input,textarea,select')?.focus();
}
board.addEventListener('click',e=>{
  const el=e.target.closest('[data-act]');if(!el)return;
  const pane=Number(el.closest('.phone').dataset.pane),v=views[pane],a=el.dataset.act,id=el.dataset.value;
  animatedId='';
  if(a==='nav')v.page=id;
  else if(a==='day')v.date=id;
  else if(a==='progress')v.progress=id;
  else if(a==='supplies')v.supplies=id;
  else if(a==='range')v.range=id;
  else if(a==='history'||a==='sites'){v.page='Progress';v.progress=a==='history'?'History':'Sites'}
  else if(a==='log'){
    if(data.records.some(r=>r.id==='this-week'))return;
    data.records.push({id:'this-week',date:today,name:'Semaglutide',time:nowTime(),site:'',note:''});animatedId='this-week';persist();notify('Dose recorded. Choose Edit entry to review.');
  }else if(a==='weight-pref'){data.weightVisible=el.checked;persist()}
  else if(a==='motion-pref'){data.reducedMotion=el.checked;persist()}
  else {sheetOpen(pane,a,id,el);return}
  render();
  if(a==='log')board.children[pane].querySelector('[data-act="entry"][data-value="this-week"]')?.focus({preventScroll:true});
});
dialog.addEventListener('click',e=>{
  const el=e.target.closest('[data-act]');if(el){sheetOpen(sheet.pane,el.dataset.act,el.dataset.value);return}
  if(e.target.closest('#dismiss,[data-close]'))dialog.close();
});
dialog.addEventListener('close',()=>{sheet=null;focusAction(returnFocus);returnFocus=null});
form.addEventListener('submit',e=>{
  e.preventDefault();if(!form.reportValidity()||!sheet)return;const f=new FormData(form),{pane,type,id}=sheet,v=views[pane];
  const val=k=>String(f.get(k)||'').trim();
  if(type==='entry'){const r=data.records.find(r=>r.id===id);Object.assign(r,{time:val('time'),site:val('site'),note:val('note')})}
  if(type==='stock'||type==='stock-add'){
    if(!val('name')){form.elements.name.focus();return}
    const s=data.stock.find(x=>x.id===id)||{id:uuid(),kind:v.supplies};
    Object.assign(s,{name:val('name'),state:val('state'),amount:Number(val('amount')),date:today});if(type==='stock-add')data.stock.push(s);
  }
  if(type==='note'||type==='note-new'){
    if(!val('text')){form.elements.text.focus();return}
    const n=data.notes.find(n=>n.id===id)||{id:uuid()};Object.assign(n,{text:val('text'),date:val('date')});if(type==='note-new')data.notes.push(n);
  }
  if(type==='weight-add'){data.weights=data.weights.filter(w=>w[0]!==val('date'));data.weights.push([val('date'),Number(val('weight'))]);data.weights.sort((a,b)=>a[0].localeCompare(b[0]))}
  if(type==='reset')data=structuredClone(initial);
  animatedId='';persist();dialog.close();render();notify(type==='reset'?'Sample journal reset.':'Saved to the sample journal.');
});
window.addEventListener('resize',()=>views.forEach((v,i)=>chart(board.children[i]?.querySelector('.chart'),v)));
render();
