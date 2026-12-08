const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const output = path.join(root, 'dist');
const pages = ['index.html','login.html','register.html','reset-password.html','dashboard.html','admin.html'];
// Fingerprint app sources so a new deployment cannot reuse an old runtime/admin module.
const crypto=require('node:crypto');
const hash=crypto.createHash('sha256');
for(const folder of ['js','css'])for(const name of fs.readdirSync(path.join(root,folder)).sort()){
 const file=path.join(root,folder,name);if(fs.statSync(file).isFile())hash.update(fs.readFileSync(file));
}
const buildVersion=hash.digest('hex').slice(0,16);
fs.mkdirSync(output, {recursive:true});
for (const file of pages) fs.copyFileSync(path.join(root,file),path.join(output,file));
for (const folder of ['assets','css','js']) fs.cpSync(path.join(root,folder),path.join(output,folder),{recursive:true});
// Keep the source compatible with Live Server; publish extensionless links on Vercel.
const routes = Object.fromEntries(pages.map(file => [file, file === 'index.html' ? '/' : '/'+file.replace(/\.html$/,'')]));
for (const page of pages) {
 const file=path.join(output,page);
 let html=fs.readFileSync(file,'utf8');
 html=html.replace(/href="(index|login|register|reset-password|dashboard|admin)\.html([?#][^"]*)?"/g,(_,name,suffix='')=>`href="${routes[name+'.html']}${suffix}"`);
 html=html.replace(/js\/runtime\.js\?v=[^" ]+/g,`js/runtime.js?v=${buildVersion}`);
 fs.writeFileSync(file,html);
 for (const match of html.matchAll(/(?:src|href)="([^"#?]+)(?:[?#][^"]*)?"/g)) {
  const ref=match[1];
  if (/^(?:https?:|mailto:|tel:|data:|\/\/)/.test(ref)) continue;
  const target=Object.entries(routes).find(([,route])=>route===ref)?.[0] || decodeURIComponent(ref).replace(/^\//,'');
  if (!fs.existsSync(path.resolve(output,target))) throw new Error(`${page}: missing ${ref}`);
 }
}
for (const name of ['auth.js','admin.js','dashboard.js','app.js','reset-password.js']) {
 const file=path.join(output,'js',name);
 let source=fs.readFileSync(file,'utf8');
 source=source.replace(/(['"])(index|login|register|reset-password|dashboard|admin)\.html\1/g,(_,quote,page)=>quote+routes[page+'.html']+quote);
 fs.writeFileSync(file,source);
}
const runtime=path.join(output,'js/runtime.js');
fs.writeFileSync(runtime,fs.readFileSync(runtime,'utf8').replace("location.replace('login.html')","location.replace('/login')"));
console.log('Static deployment prepared with clean URLs: /login, /register, /dashboard, /admin, /reset-password.');
