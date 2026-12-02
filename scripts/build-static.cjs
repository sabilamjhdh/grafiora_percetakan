const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const output = path.join(root, 'dist');
const pages = ['index.html','login.html','register.html','reset-password.html','dashboard.html','admin.html'];
fs.mkdirSync(output, {recursive:true});
for (const file of pages) fs.copyFileSync(path.join(root,file),path.join(output,file));
for (const folder of ['assets','css','js']) fs.cpSync(path.join(root,folder),path.join(output,folder),{recursive:true});
for (const page of pages) {
 const html = fs.readFileSync(path.join(output,page),'utf8');
 for (const match of html.matchAll(/(?:src|href)="([^"#?]+)(?:[?#][^"]*)?"/g)) {
  const ref=match[1];
  if (/^(?:https?:|mailto:|tel:|data:|\/\/)/.test(ref)) continue;
  if (!fs.existsSync(path.resolve(output,decodeURIComponent(ref)))) throw new Error(`${page}: missing ${ref}`);
 }
}
console.log('Static deployment prepared: six pages, assets, CSS and JavaScript.');
