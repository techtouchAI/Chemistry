const fs=require('fs'),vm=require('vm'),assert=require('assert');
const values={};const ctx={console,TextEncoder,Blob,Date,Math,document:{addEventListener(){},createElement(){return {click(){}}}},URL:{createObjectURL(){return 'blob:test'},revokeObjectURL(){}},setTimeout(){},localStorage:{getItem:k=>values[k]||null,setItem:(k,v)=>{values[k]=v}},alert(){},confirm(){return true}};vm.createContext(ctx);
vm.runInContext(fs.readFileSync('exam-bank.js','utf8')+'\n'+fs.readFileSync('exam.js','utf8')+`\nconst books={1:{name:'الأول',units:[['أ'],['ب'],['ج'],['د']]},2:{name:'الثاني',units:[['أ'],['ب'],['ج'],['د'],['ه'],['و']]}};let state={grade:1};const load=(k,f)=>JSON.parse(localStorage.getItem('chem-'+k)||'null')??f;const save=(k,v)=>localStorage.setItem('chem-'+k,JSON.stringify(v));const esc=s=>String(s??'');const openView=()=>{};const render=()=>{};`,ctx);
for(let grade of [1,2]){
 const result=vm.runInContext(`state.grade=${grade}; examNew(); ({count:examSession.slots.length, deficits:examSession.slots.filter(s=>s.items.length<s.count).map(s=>s.type),ids:examSession.slots.flatMap(s=>s.items.map(q=>q.id)), saved:examPapers().length,html:examPaperHTML()})`,ctx);
 assert.equal(result.count,8);assert.deepEqual(Array.from(result.deficits),[]);assert.equal(new Set(result.ids).size,result.ids.length);assert(result.saved>0);assert(result.html.includes('الإجابة عن أربعة أسئلة فقط، لكل سؤال ٢٥ درجة'));
 console.log(`grade ${grade}: ${result.ids.length} distinct items, 8 populated parts`);
}
vm.runInContext(`examSession.chapters=[6];examGenerate();`,ctx);assert(vm.runInContext('examSession.slots.some(s=>s.items.length<s.count)',ctx));
vm.runInContext(`examSession.chapters=[];examGenerate();`,ctx);assert.equal(vm.runInContext('examSession.slots.flatMap(s=>s.items).length',ctx),0);
console.log('scope shortages and empty scope are explicit');
(async()=>{const blob=vm.runInContext(`examZip({'[Content_Types].xml':'<Types/>','_rels/.rels':'<Relationships/>','word/document.xml':'<document/>'})`,ctx);const data=Buffer.from(await blob.arrayBuffer());assert.equal(data.readUInt32LE(0),0x04034b50);assert.equal(data.readUInt32LE(data.length-22),0x06054b50);fs.writeFileSync('/tmp/chem-exam-test.docx',data);console.log('DOCX zip structure generated')})().catch(e=>{console.error(e);process.exitCode=1});
for(let grade of [1,2]) for(const scope of ['book','handout','all']) {
 vm.runInContext(`state.grade=${grade};examNew();examSession.sourceScope='${scope}';examSession.chapters=examDefaultChapters(${grade},'final');examGenerate();`,ctx);
 const questions=vm.runInContext('examSession.slots.flatMap(s=>s.items)',ctx);
 assert(questions.length>0);
 assert(questions.every(q=>scope==='all'||(scope==='handout')===(q.sourceKind==='handout')));
 assert.equal(new Set(questions.map(q=>q.text.normalize('NFKC').replace(/[أإآ]/g,'ا').replace(/[ًٌٍَُِّْـ]/g,'').replace(/\s+/g,' ').trim())).size,questions.length);
 for(const q of questions.filter(q=>q.sourceKind==='handout')) assert(Number.isInteger(q.page)&&q.page>=1&&q.page<=(q.grade===1?85:87));
}
console.log('source filters, handout citation pages and duplicate text: OK');
// Exercise the actual DOCX exporter, including grouping paragraphs of one question.
(async()=>{let created;ctx.URL.createObjectURL=blob=>{created=blob;return 'blob:test'};vm.runInContext('state.grade=1;examNew();examDownloadDocx()',ctx);assert(created);let bytes=Buffer.from(await created.arrayBuffer());assert(bytes.includes(Buffer.from('word/document.xml')));assert(bytes.includes(Buffer.from('<w:keepNext/>')));fs.writeFileSync('/tmp/chem-actual-exam.docx',bytes);console.log('Actual DOCX groups question paragraphs')})().catch(e=>{console.error(e);process.exitCode=1});
(async()=>{let created;ctx.URL.createObjectURL=blob=>{created=blob;return 'blob:test2'};vm.runInContext(`state.grade=1;examNew();examSession.teacherRight='أ. محمد العلي';examSession.teacherLeft='أ. سارة حسن';examDownloadDocx()`,ctx);assert(created);let bytes=Buffer.from(await created.arrayBuffer());assert(bytes.includes(Buffer.from('أ. محمد العلي')));assert(bytes.includes(Buffer.from('أ. سارة حسن')));console.log('DOCX carries both teacher names: OK')})().catch(e=>{console.error(e);process.exitCode=1});
vm.runInContext('state.grade=1;examNew();examPicker={i:0,j:0,query:""}',ctx);
const picker=vm.runInContext('examPickerCandidates()',ctx);assert(picker.every(q=>q.type==='def'));assert(picker.length>0);assert(vm.runInContext('examValidPaper(examSession)',ctx));assert(!vm.runInContext('examValidPaper({id:"bad"})',ctx));console.log('Replacement picker and backup validation: OK');
(async()=>{let original=vm.runInContext('examClone(examSession)',ctx);original.id='import-test-paper';let backup={format:'chemistry-exam-backup',version:1,papers:[original]};await ctx.examImportBackup({size:100,text:async()=>JSON.stringify(backup)});assert(vm.runInContext('examPapers().some(p=>p.id==="import-test-paper")',ctx));let before=vm.runInContext('examPapers().length',ctx);await ctx.examImportBackup({size:100,text:async()=>JSON.stringify({format:'chemistry-exam-backup',version:1,papers:[{id:'bad'}]})});assert.equal(vm.runInContext('examPapers().length',ctx),before);console.log('Backup merge and rejection of invalid data: OK')})().catch(e=>{console.error(e);process.exitCode=1});
assert.equal(vm.runInContext(`examFormatText('الصيغة Mg(OH)₂ والمعادلة 2H₂ + O₂ → 2H₂O')`,ctx),'الصيغة <bdi dir="ltr">Mg(OH)₂</bdi> والمعادلة <bdi dir="ltr">2H₂ + O₂ → 2H₂O</bdi>');
assert.equal(vm.runInContext(`examNormalizeText('ما المقصود بعلم الكيمياء؟')===examNormalizeText('علم الكيمياء')`,ctx),true);
console.log('Chemical formula direction and duplicate normalization: OK');

// Single-sheet fitting: shrink content until it fits one A4 page.
{
  const model=h=>({height:h,avail:1000});
  let r=ctx.examShrinkToFit(s=>model(1000*s));
  assert.equal(r.fitted,true);assert.equal(r.scale,1);
  r=ctx.examShrinkToFit(s=>model(2000*s));
  assert.equal(r.fitted,true);assert(Math.abs(r.scale-0.5)<0.01);
  r=ctx.examShrinkToFit(s=>model(100000*s));
  assert.equal(r.scale,0.3);assert.equal(r.fitted,false);
  console.log('Single-sheet shrink-to-fit math: OK');
}
// Editing the wording of a part that contains items must ask first.
{
  let asked='';
  ctx.confirm=(msg)=>{asked=msg;return false};
  assert.equal(vm.runInContext(`examConfirmWordingEdit({items:[{id:'a',text:'t',answer:''}]})`,ctx),false);
  assert(asked.includes('بند')&&asked.includes('المنطوق'));
  assert.equal(vm.runInContext(`examConfirmWordingEdit({items:[]})`,ctx),true);
  assert.equal(vm.runInContext(`examConfirmWordingEdit({})`,ctx),true);
  ctx.confirm=()=>true;
  console.log('Wording edit confirmation for populated parts: OK');
}
// Word export shrinks the font (never below 7pt) so the sheet stays one page.
{
  vm.runInContext(`examNew();examSession.fontSize=16;examSession.slots=[{type:'def',label:'عرف',count:1,marks:5,items:[{id:'m1',text:'س قصير',answer:'ج'}]}]`,ctx);
  const short=vm.runInContext('examDocxFitFontSize(examSession)',ctx);
  assert.equal(short,16);
  vm.runInContext(`state.grade=1;examNew();examSession.fontSize=16;`,ctx);
  vm.runInContext(`examSession.slots[0].items=Array.from({length:20},(_,i)=>({id:'x'+i,text:'سؤال طويل جدا '.repeat(30)+i,answer:'إجابة'}));examSession.slots[0].count=20;`,ctx);
  const shrunk=vm.runInContext('examDocxFitFontSize(examSession)',ctx);
  assert(shrunk<16&&shrunk>=7);
  console.log('DOCX one-page font fit: OK');
  // The answers edition is never forced onto one page («دون اجبار»): it keeps
  // the configured font and flows onto extra sheets.
  vm.runInContext('examShowAnswers=true',ctx);
  const natural=vm.runInContext('examDocxFitFontSize(examSession)',ctx);
  assert.equal(natural,16);
  vm.runInContext('examShowAnswers=false',ctx);
  console.log('DOCX answers edition flows without font compression: OK');
}
// Natural pagination packs blocks onto extra sheets without forcing one page.
{
  const pack=ctx.examPackPages;
  assert.deepEqual(pack([500,500,500],1000),[[0,1],[2]]);
  assert.deepEqual(pack([300],1000),[[0]]);
  assert.deepEqual(pack([1500],1000),[[0]]);
  assert.deepEqual(pack([],1000),[[]]);
  assert.deepEqual(pack([400,400,400],800),[[0,1],[2]]);
  console.log('Natural page packing for the answers edition: OK');
}
// Preview fit zoom (width / whole page) and inline in-sheet editing.
{
  assert.equal(ctx.examFitZoomPercent(800,600,800,1200,false),100);
  assert.equal(ctx.examFitZoomPercent(400,600,800,1200,false),50);
  assert.equal(ctx.examFitZoomPercent(800,600,800,1200,true),50); // limited by height
  assert.equal(ctx.examFitZoomPercent(1600,3000,800,1200,true),200); // max clamp
  assert.equal(ctx.examFitZoomPercent(80,600,800,1200,false),25); // min clamp
  assert.equal(ctx.examFitZoomPercent(800,600,0,1200,true),100); // degenerate width
  vm.runInContext(`state.grade=1;examNew();examShowAnswers=true;`,ctx);
  const editable=vm.runInContext('examPaperHTML(true)',ctx);
  assert(editable.includes('contenteditable="true"'));
  for(const key of ['school','title','year','duration','note','footer1','footer2','slot-label','slot-marks','item-text','item-answer'])
    assert(editable.includes(`data-sheet-edit="${key}"`),key);
  assert(editable.includes('sheet-editing'));
  const plain=vm.runInContext('examPaperHTML()',ctx);
  assert(!plain.includes('contenteditable'));
  assert(!plain.includes('sheet-editing'));
  // Committing an in-sheet edit updates the session (undoable, persisted) and the rendered sheet.
  assert.equal(vm.runInContext(`examApplySheetEdit('title',0,0,'عنوان معدّل داخل الورقة')`,ctx),true);
  assert.equal(vm.runInContext('examSession.title',ctx),'عنوان معدّل داخل الورقة');
  assert(vm.runInContext('examPaperHTML()',ctx).includes('عنوان معدّل داخل الورقة'));
  assert.equal(vm.runInContext(`examApplySheetEdit('title',0,0,'عنوان معدّل داخل الورقة')`,ctx),false); // unchanged: no-op
  vm.runInContext(`examApplySheetEdit('slot-marks',0,0,'250')`,ctx);
  assert.equal(vm.runInContext('examSession.slots[0].marks',ctx),100); // clamped like the side panel
  vm.runInContext(`examApplySheetEdit('slot-label',0,0,'منطوق معدّل')`,ctx);
  assert.equal(vm.runInContext('examSession.slots[0].label',ctx),'منطوق معدّل');
  const before=vm.runInContext('examSession.slots[0].items[0].text+\"|\"+examSession.slots[0].items[0].answer',ctx);
  vm.runInContext(`examApplySheetEdit('item-text',0,0,'سؤال معدّل داخل الورقة')`,ctx);
  vm.runInContext(`examApplySheetEdit('item-answer',0,0,'إجابة معدّلة')`,ctx);
  assert.equal(vm.runInContext('examSession.slots[0].items[0].text',ctx),'سؤال معدّل داخل الورقة');
  assert.equal(vm.runInContext('examSession.slots[0].items[0].answer',ctx),'إجابة معدّلة');
  assert.equal(vm.runInContext('examSession.slots[0].items[0].edited',ctx),true);
  assert(vm.runInContext('examPaperHTML()',ctx).includes('سؤال معدّل داخل الورقة'));
  assert.notEqual(before,'سؤال معدّل داخل الورقة|إجابة معدّلة');
  vm.runInContext(`examApplySheetEdit('footer1',0,0,'بالتوفيق للجميع')`,ctx);
  assert(vm.runInContext('examPaperHTML()',ctx).includes('بالتوفيق للجميع'));
  assert(vm.runInContext('examPaperHTML()',ctx).includes('لجنة الكيمياء'));
  assert.equal(vm.runInContext(`examApplySheetEdit('unknown-field',0,0,'x')`,ctx),false);
  assert.equal(vm.runInContext('examSession.unknownField',ctx),undefined);
  console.log('Preview fit zoom and in-sheet editing: OK');
}
// Teacher names on both sides, five-question grouping, custom part counts.
{
  assert.equal(vm.runInContext(`examQuestionGroups(examTemplates[1].map(([type,label])=>({type,label}))).length`,ctx),5);
  assert.equal(vm.runInContext(`examQuestionGroups(examTemplates[2].map(([type,label])=>({type,label}))).length`,ctx),5);
  assert.equal(vm.runInContext(`examQuestionNumber('س٢ / أ) ارسم')`,ctx),2);
  assert.equal(vm.runInContext(`examQuestionNumber('ب) أجب')`,ctx),null);
  const validity=vm.runInContext(`(()=>{const mk=n=>({id:'t'+n,grade:1,title:'x',chapters:[1],fontSize:16,lineHeight:1.7,teacherRight:'أ. محمد',teacherLeft:'أ. سارة',slots:Array.from({length:n},(_,i)=>({type:'explain',label:'س'+(i+1),count:1,marks:5,items:[]}))});return {few:examValidPaper(mk(3)),many:examValidPaper(mk(25)),longTeacher:examValidPaper({...mk(3),teacherRight:'x'.repeat(201)})}})()`,ctx);
  assert.equal(validity.few,true);assert.equal(validity.many,false);assert.equal(validity.longTeacher,false);
  const html=vm.runInContext(`state.grade=1;examNew();examSession.teacherRight='أ. محمد العلي';examSession.teacherLeft='أ. سارة حسن';examPaperHTML()`,ctx);
  assert(html.includes('أ. محمد العلي')&&html.includes('أ. سارة حسن'));
  assert.equal((html.match(/exam-question"/g)||[]).length,5);
  console.log('Teacher names, five-question grouping and custom counts: OK');
}
