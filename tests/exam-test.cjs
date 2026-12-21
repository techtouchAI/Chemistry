const fs=require('fs'),vm=require('vm'),assert=require('assert');
const values={};const ctx={console,TextEncoder,Blob,Date,Math,document:{addEventListener(){},createElement(){return {click(){}}}},URL:{createObjectURL(){return 'blob:test'},revokeObjectURL(){}},setTimeout(){},localStorage:{getItem:k=>values[k]||null,setItem:(k,v)=>{values[k]=v}},alert(){},confirm(){return true}};vm.createContext(ctx);
vm.runInContext(fs.readFileSync('exam-bank.js','utf8')+'\n'+fs.readFileSync('exam.js','utf8')+`\nconst books={1:{name:'الأول',units:[['أ'],['ب'],['ج'],['د']]},2:{name:'الثاني',units:[['أ'],['ب'],['ج'],['د'],['ه'],['و']]}};let state={grade:1};const load=(k,f)=>JSON.parse(localStorage.getItem('chem-'+k)||'null')??f;const save=(k,v)=>localStorage.setItem('chem-'+k,JSON.stringify(v));const esc=s=>String(s??'');const openView=()=>{};const render=()=>{};`,ctx);
for(let grade of [1,2]){
 const result=vm.runInContext(`state.grade=${grade}; examNew(); ({count:examSession.slots.length, deficits:examSession.slots.filter(s=>s.items.length<s.count).map(s=>s.type),ids:examSession.slots.flatMap(s=>s.items.map(q=>q.id)), saved:examPapers().length,html:examPaperHTML()})`,ctx);
 assert.equal(result.count,12);assert.deepEqual(Array.from(result.deficits),[]);assert.equal(new Set(result.ids).size,result.ids.length);assert(result.saved>0);assert(result.html.includes('الإجابة عن خمسة'));
 console.log(`grade ${grade}: ${result.ids.length} distinct items, 12 populated parts`);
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
 for(const q of questions.filter(q=>q.sourceKind==='handout')) assert([5,10,20,40,50,60,70,80].includes(q.page));
}
console.log('source filters, handout citation pages and duplicate text: OK');
// Exercise the actual DOCX exporter, including grouping paragraphs of one question.
(async()=>{let created;ctx.URL.createObjectURL=blob=>{created=blob;return 'blob:test'};vm.runInContext('state.grade=1;examNew();examDownloadDocx()',ctx);assert(created);let bytes=Buffer.from(await created.arrayBuffer());assert(bytes.includes(Buffer.from('word/document.xml')));assert(bytes.includes(Buffer.from('<w:keepNext/>')));fs.writeFileSync('/tmp/chem-actual-exam.docx',bytes);console.log('Actual DOCX groups question paragraphs')})().catch(e=>{console.error(e);process.exitCode=1});
vm.runInContext('state.grade=1;examNew();examPicker={i:0,j:0,query:""}',ctx);
const picker=vm.runInContext('examPickerCandidates()',ctx);assert(picker.every(q=>q.type==='def'));assert(picker.length>0);assert(vm.runInContext('examValidPaper(examSession)',ctx));assert(!vm.runInContext('examValidPaper({id:"bad"})',ctx));console.log('Replacement picker and backup validation: OK');
(async()=>{let original=vm.runInContext('examClone(examSession)',ctx);original.id='import-test-paper';let backup={format:'chemistry-exam-backup',version:1,papers:[original]};await ctx.examImportBackup({size:100,text:async()=>JSON.stringify(backup)});assert(vm.runInContext('examPapers().some(p=>p.id==="import-test-paper")',ctx));let before=vm.runInContext('examPapers().length',ctx);await ctx.examImportBackup({size:100,text:async()=>JSON.stringify({format:'chemistry-exam-backup',version:1,papers:[{id:'bad'}]})});assert.equal(vm.runInContext('examPapers().length',ctx),before);console.log('Backup merge and rejection of invalid data: OK')})().catch(e=>{console.error(e);process.exitCode=1});
assert.equal(vm.runInContext(`examFormatText('الصيغة Mg(OH)₂ والمعادلة 2H₂ + O₂ → 2H₂O')`,ctx),'الصيغة <bdi dir="ltr">Mg(OH)₂</bdi> والمعادلة <bdi dir="ltr">2H₂ + O₂ → 2H₂O</bdi>');
assert.equal(vm.runInContext(`examNormalizeText('ما المقصود بعلم الكيمياء؟')===examNormalizeText('علم الكيمياء')`,ctx),true);
console.log('Chemical formula direction and duplicate normalization: OK');
