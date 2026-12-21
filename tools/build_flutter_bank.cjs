// Export the reviewed bank and the two image-based templates for Flutter.
const fs=require('fs'),vm=require('vm');
const ctx={document:{addEventListener(){}},TextEncoder,Blob,console};vm.createContext(ctx);
vm.runInContext(fs.readFileSync('exam-bank.js','utf8')+'\n'+fs.readFileSync('exam.js','utf8'),ctx);
const data=vm.runInContext('JSON.stringify({version:1,items:chemistryBank,templates:examTemplates},null,2)',ctx)+'\n';
const target='assets/content/chemistry_bank.json';
if(process.argv.includes('--check')){if(!fs.existsSync(target)||fs.readFileSync(target,'utf8')!==data){console.error('Flutter bank is out of date');process.exit(1)}console.log('Flutter bank is current');}
else {fs.mkdirSync('assets/content',{recursive:true});fs.writeFileSync(target,data);console.log('Flutter bank generated');}
