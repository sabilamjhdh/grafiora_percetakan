const xml = value => String(value ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g,'');
const rupiah = value => new Intl.NumberFormat('id-ID', {style:'currency',currency:'IDR',maximumFractionDigits:0}).format(value);
const number = value => Math.max(0, Number(value) || 0);
export function buildReport(orders, period, generatedAt = new Date()) {
  const range=typeof period==='object'&&period!==null?period:null;
  if(range&&(!/^\d{4}-\d{2}-\d{2}$/.test(range.start)||!/^\d{4}-\d{2}-\d{2}$/.test(range.end)||range.start>range.end))throw new Error('Rentang tanggal tidak valid.');
  if (!range&&!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) throw new Error('Pilih periode laporan yang valid.');
  const selected = orders.filter(order => {
    const date = new Date(order.createdAt || order.created_at || order.date);
    if(range){if(Number.isNaN(date.getTime()))return false;const day=date.toLocaleDateString('sv-SE',{timeZone:'Asia/Jakarta'});return day>=range.start&&day<=range.end;}
    return !Number.isNaN(date.getTime()) && new Intl.DateTimeFormat('sv-SE',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit'}).format(date) === period;
  });
  const headers = ['No. Pesanan','Tanggal','Pelanggan','Produk','Pengambilan','Status','Pembayaran','Tagihan (Rp)','Dibayar (Rp)','Sisa (Rp)'];
  const rows = selected.map(order => {
    const total = number(order.afterDiscount ?? order.finalTotal ?? order.totalAfterDiscount ?? (number(order.total)-number(order.discount)));
    const paid = number(order.paidAmount);
    const date = new Date(order.createdAt || order.created_at || order.date).toLocaleDateString('id-ID',{timeZone:'Asia/Jakarta'});
    return [order.id,date,order.customerName || order.customer_name || 'Pelanggan',order.product || order.items?.map(item => item.name || item.productId).join(', ') || '-',order.deliveryMethod || 'Ambil di Toko',order.status || '-',order.paymentStatus || '-',total,paid,order.status === 'Dibatalkan' ? 0 : Math.max(0,total-paid)];
  });
  const active = rows.filter(row => row[5] !== 'Dibatalkan');
  const sum = (items,index) => items.reduce((total,row) => total+row[index],0);
  return {period:range?range.start+'_'+range.end:period, title:'Laporan Pesanan dan Pembayaran', label:range?range.start+' sampai '+range.end:new Date(`${period}-01T00:00:00+07:00`).toLocaleDateString('id-ID',{month:'long',year:'numeric',timeZone:'Asia/Jakarta'}),generated:new Date(generatedAt).toLocaleString('id-ID',{timeZone:'Asia/Jakarta'}),headers,rows,summary:[['Jumlah pesanan',rows.length],['Pesanan selesai',rows.filter(row => ['Selesai','Diterima'].includes(row[5])).length],['Pesanan dibatalkan',rows.length-active.length],['Total tagihan non-batal (Rp)',sum(active,7)],['Pembayaran terverifikasi pesanan periode ini (Rp)',sum(rows,8)],['Sisa tagihan non-batal (Rp)',sum(active,9)]]};
}

const storeAddress = 'Jl. Pedati 1 No.51, RT.14/RW.10, Bidara Cina, Jatinegara, Jakarta Timur, DKI Jakarta 13330';
const reportNumber = report => `LAP/SP/${report.period.replace('-', '/')}`;
const portraitHeaders = ["Pesanan / Pelanggan", "Produk / Status", "Tagihan (Rp)", "Dibayar (Rp)", "Sisa (Rp)"];
const portraitRows = report => report.rows.map(row => [[row[0],row[1],row[2]].join("\n"),[row[3],row[4],row[5],row[6]].join("\n"),...row.slice(7)]);
export function reportHtml(report) {
  const table = `<div class="report-table-scroll"><table class="report-detail-table"><thead><tr>${portraitHeaders.map((value,i)=>`<th class="${i>=2?'report-number':''}">${xml(value)}</th>`).join('')}</tr></thead><tbody>${portraitRows(report).map(row=>`<tr>${row.map((value,i)=>`<td class="${i>=2?'report-number':''}">${xml(typeof value==='number'?rupiah(value):value).replaceAll('\n','<br>')}</td>`).join('')}</tr>`).join('')}</tbody><tfoot><tr><th colspan="2">TOTAL TAGIHAN NON-BATAL / PEMBAYARAN / SISA</th>${report.summary.slice(3).map(([,value])=>`<td class="report-number">${xml(rupiah(value))}</td>`).join('')}</tr></tfoot></table></div>`;
  return `<header class="report-letterhead"><img src="assets/Solo%20Percetakan%20Logo.png" alt="Solo Percetakan"><div><strong>SOLO PERCETAKAN</strong><p>Jasa Percetakan &amp; Produksi Media Promosi</p><p>${xml(storeAddress)}</p></div></header><div class="report-document-title"><span>LAPORAN BULANAN</span><h1>${xml(report.title)}</h1><p>Periode ${xml(report.label)}</p></div><div class="report-document-meta"><span>Nomor: <strong>${xml(reportNumber(report))}</strong></span><span>Diterbitkan: ${xml(report.generated)} WIB</span></div><h2><span>01</span> Ringkasan Usaha</h2><div class="report-financial-cards">${report.summary.slice(3).map(([label,value],i)=>`<div><span>${['Total Tagihan Non-Batal','Pembayaran Terverifikasi','Sisa Tagihan Non-Batal'][i]}</span><strong>${xml(rupiah(value))}</strong></div>`).join('')}</div><div class="report-order-counts">${report.summary.slice(0,3).map(([label,value])=>`<span>${xml(label)} <strong>${value}</strong></span>`).join('')}</div><h2><span>02</span> Rincian Pesanan dan Pembayaran</h2>${report.rows.length?table:'<p class="report-empty">Tidak ada transaksi pesanan pada periode yang dipilih.</p>'}<div class="report-signatures"><div><p>Disusun oleh,</p><div></div><strong>Admin Solo Percetakan</strong></div><div><p>Diperiksa / disetujui oleh,</p><div></div><strong>Pemilik / Penanggung Jawab</strong></div></div><footer class="report-document-footer"><span>${xml(reportNumber(report))}</span><span>Solo Percetakan · Laporan Internal</span></footer>`;
}

// Store-only ZIP keeps Office exports self-contained and usable without a CDN.
export function zipFiles(files) {
  const encoder = new TextEncoder(); const parts=[]; const central=[]; let offset=0;
  const bytes = (size,values) => { const data=new Uint8Array(size); const view=new DataView(data.buffer); for(const [pos,value,width] of values) width===2?view.setUint16(pos,value,true):view.setUint32(pos,value,true); return data; };
  for(const [name,source] of Object.entries(files)) {
    const filename=encoder.encode(name), data=encoder.encode(source); let crc=0xffffffff;
    for(const byte of data) {crc^=byte; for(let i=0;i<8;i++) crc=(crc>>>1)^((crc&1)?0xedb88320:0); } crc=(crc^0xffffffff)>>>0;
    const local=bytes(30,[[0,0x04034b50,4],[4,20,2],[6,0x800,2],[14,crc,4],[18,data.length,4],[22,data.length,4],[26,filename.length,2]]);
    const entry=bytes(46,[[0,0x02014b50,4],[4,20,2],[6,20,2],[8,0x800,2],[16,crc,4],[20,data.length,4],[24,data.length,4],[28,filename.length,2],[42,offset,4]]);
    parts.push(local,filename,data); central.push(entry,filename); offset+=local.length+filename.length+data.length;
  }
  const length=central.reduce((sum,item)=>sum+item.length,0);
  const end=bytes(22,[[0,0x06054b50,4],[8,Object.keys(files).length,2],[10,Object.keys(files).length,2],[12,length,4],[16,offset,4]]);
  return new Blob([...parts,...central,end]);
}
const relationship = (type,target) => `<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/${type}" Target="${target}"/></Relationships>`;
const contentTypes = overrides => `<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>${overrides}</Types>`;
export function reportWord(report) {
  const p = (text,bold=false,align='left',size=20) => `<w:p><w:pPr><w:jc w:val="${align}"/><w:spacing w:before="60" w:after="120"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>${bold?'<w:b/><w:color w:val="193B61"/>':''}<w:sz w:val="${size}"/></w:rPr><w:t xml:space="preserve">${xml(text)}</w:t></w:r></w:p>`;
  const table = (headers,rows) => `<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders>${['top','left','bottom','right','insideH','insideV'].map(side=>`<w:${side} w:val="single" w:sz="4" w:color="D9E2EC"/>`).join('')}</w:tblBorders></w:tblPr>${[headers,...rows].map((row,i)=>`<w:tr>${i===0?'<w:trPr><w:tblHeader/></w:trPr>':''}${row.map(value=>`<w:tc><w:tcPr>${i===0?'<w:shd w:fill="EAF2FA"/>':''}</w:tcPr>${String(typeof value==='number'?rupiah(value):value).split('\n').map(part=>p(part,i===0,typeof value==='number'?'right':'left',18)).join('')}</w:tc>`).join('')}</w:tr>`).join('')}</w:tbl>`;
  const body=p('SOLO PERCETAKAN',true,'center',32)+p('Jasa Percetakan & Produksi Media Promosi',false,'center')+p(storeAddress,false,'center',18)+p('LAPORAN PESANAN DAN PEMBAYARAN',true,'center',28)+p(`Periode ${report.label}`,true,'center',22)+p(`Nomor: ${reportNumber(report)} | Diterbitkan: ${report.generated} WIB`,false,'left',18)+p('01  RINGKASAN USAHA',true)+table(['Keterangan','Nilai'],report.summary.map(([label,value])=>[label,label.includes('(Rp)')?rupiah(value):String(value)]))+p('02  RINCIAN PESANAN DAN PEMBAYARAN',true)+(report.rows.length?table(portraitHeaders,portraitRows(report)):p('Belum ada pesanan pada periode ini.'))+p('Disusun oleh,                                          Diperiksa / disetujui oleh,',false,'right')+p(' ')+p(' ')+p('Admin Solo Percetakan                             Pemilik / Penanggung Jawab',true,'right');
  return zipFiles({'[Content_Types].xml':contentTypes('<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'),'_rels/.rels':relationship('officeDocument','word/document.xml'),'word/document.xml':`<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>${body}<w:sectPr><w:pgSz w:w="11906" w:h="16838" w:orient="portrait"/><w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr></w:body></w:document>`});
}
export function reportExcel(report) {
  const sheet = (rows,widths) => `<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" state="frozen"/></sheetView></sheetViews><cols>${widths.map((width,i)=>`<col min="${i+1}" max="${i+1}" width="${width}" customWidth="1"/>`).join('')}</cols><sheetData>${rows.map((row,i)=>`<row r="${i+1}">${row.map((value,j)=>`<c r="${String.fromCharCode(65+j)}${i+1}" s="${i===0?1:typeof value==='number'?2:3}" ${typeof value==='number'?'t="n"': 't="inlineStr"'}>${typeof value==='number'?`<v>${value}</v>`:`<is><t xml:space="preserve">${xml(value)}</t></is>`}</c>`).join('')}</row>`).join('')}</sheetData><autoFilter ref="A1:${String.fromCharCode(64+widths.length)}${rows.length}"/><pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.2" footer="0.2"/><pageSetup orientation="portrait" paperSize="9" fitToWidth="1" fitToHeight="0"/></worksheet>`;
  return zipFiles({'xl/styles.xml':'<?xml version="1.0" encoding="UTF-8"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/><color rgb="FF164774"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEAF2FA"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyAlignment="1"><alignment wrapText="1" vertical="top"/></xf><xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment wrapText="1" vertical="top"/></xf></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>','[Content_Types].xml':contentTypes('<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'),'_rels/.rels':relationship('officeDocument','xl/workbook.xml'),'xl/workbook.xml':'<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Ringkasan" sheetId="1" r:id="rId1"/><sheet name="Pesanan" sheetId="2" r:id="rId2"/></sheets></workbook>','xl/_rels/workbook.xml.rels':'<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>','xl/worksheets/sheet1.xml':sheet([['SOLO PERCETAKAN','Laporan Usaha'],['Alamat Toko',storeAddress],['Nomor Laporan',reportNumber(report)],['Periode',report.label],['Dibuat (WIB)',report.generated],...report.summary],[65,65]),'xl/worksheets/sheet2.xml':sheet([report.headers,...report.rows],[30,16,24,32,22,24,30,20,20,20])});
}

// A4 portrait PDF with repeated table headings and wrapped cells on every page.
export function reportPdf(report) {
  const ascii = value => String(value).normalize('NFKD').replace(/[^\x20-\x7e]/g,'?');
  const safe = value => ascii(value).replaceAll('\\','\\\\').replaceAll('(','\\(').replaceAll(')','\\)');
  const widths=[145,162,80,80,80];
  const headings=['Pesanan / Pelanggan','Produk / Status','Tagihan (Rp)','Dibayar (Rp)','Sisa (Rp)'];
  const pages=[]; let commands='',y=0;
  const text=(value,x,top,size=9,bold=false,color='0.12 0.20 0.29')=>{commands+=`${color} rg BT /${bold?'F2':'F1'} ${size} Tf 1 0 0 1 ${x} ${top} Tm (${safe(value)}) Tj ET\n`;};
  const line=(top)=>{commands+=`0.84 0.88 0.92 RG 24 ${top} m 571 ${top} l S\n`;};
  const wrap=(value,width)=>{
    const result=[]; let rest=ascii(value);
    const measure=text=>[...text].reduce((sum,c)=>sum+(/[ilI.,: ']/.test(c)?2.2:/[MW@]/.test(c)?7.5:4.7),0);
    while(measure(rest)>width){let n=1;while(n<rest.length&&measure(rest.slice(0,n+1))<=width)n++;const space=rest.lastIndexOf(' ',n);if(space>n/2)n=space;result.push(rest.slice(0,n));rest=rest.slice(n).trimStart();}
    result.push(rest);return result;
  };
  const heading=()=>{commands+=`0.14 0.29 0.44 rg 24 ${y-12} 547 25 re f\n`;let x=30; headings.forEach((value,i)=>{text(value,x,y-2,8,true,'1 1 1');x+=widths[i];});y-=28;};
  const page=(continued=false)=>{
    if(commands)pages.push(commands);commands='';
    text('SOLO PERCETAKAN',28,809,18,true);
    text('Jasa Percetakan & Produksi Media Promosi',28,794,9);
    text('Jl. Pedati 1 No.51, Bidara Cina, Jatinegara, Jakarta Timur 13330',28,780,8);line(768);
    text('LAPORAN PESANAN DAN PEMBAYARAN',89,745,14,true);
    text(`Periode: ${report.label} | ${reportNumber(report)}`,140,727,10);
    text(`Diterbitkan: ${report.generated} WIB`,28,709,8);y=688;
    if(continued){text('RINCIAN PESANAN (LANJUTAN)',28,y,10,true);y-=22;}
  };
  page();
  report.summary.slice(3).forEach(([,value],i)=>{const x=24+i*185;commands+=`0.96 0.98 1 rg ${x} ${y-43} 177 52 re f\n`;text(['Total Tagihan Non-Batal','Pembayaran Terverifikasi','Sisa Tagihan Non-Batal'][i],x+12,y-6,8);text(rupiah(value),x+12,y-29,14,true);});
  y-=61;text(report.summary.slice(0,3).map(([label,value])=>`${label}: ${value}`).join('     |     '),28,y,9);
  y-=24;text('RINCIAN PESANAN DAN PEMBAYARAN',28,y,10,true);y-=23;heading();
  for(const [index,row] of report.rows.entries()){
    const values=[[row[0],row[1],row[2]],[row[3],row[4],row[5],row[6]],[rupiah(row[7])],[rupiah(row[8])],[rupiah(row[9])]];
    const cells=values.map((lines,i)=>lines.flatMap(value=>wrap(value,widths[i]-12)));
    const height=Math.max(...cells.map(cell=>cell.length))*11+9;
    if(y-height<40){page(true);heading();}
    if(index%2===1)commands+=`0.97 0.98 0.99 rg 24 ${y-height+10} 547 ${height} re f\n`;
    let x=30;cells.forEach((lines,i)=>{lines.forEach((value,j)=>{
      const right=i>=2?x+widths[i]-12-value.length*4.7:x;
      text(value,right,y-j*11,9,j===0&&i===0);
    });x+=widths[i];});
    y-=height;line(y+9);
  }
  if(!report.rows.length){text('Belum ada pesanan pada periode ini.',28,y,10);y-=25;}
  // Reserve only the actual signature height, avoiding a mostly empty second page.
  if(y<82)page();
  y-=13;text('Disusun oleh,',260,y,9);text('Diperiksa / disetujui oleh,',420,y,9);
  y-=35;text('Admin Solo Percetakan',235,y,9,true);text('Pemilik / Penanggung Jawab',390,y,9,true);
  pages.push(commands);
  const objects=['<< /Type /Catalog /Pages 2 0 R >>','', '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>'];const ids=[];
  pages.forEach((stream,index)=>{stream+=`0.40 0.46 0.53 rg BT /F1 7 Tf 1 0 0 1 24 27 Tm (Solo Percetakan | Halaman ${index+1}/${pages.length}) Tj ET\n`;const id=objects.length+1;ids.push(id);objects.push(`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${id+1} 0 R >>`);objects.push(`<< /Length ${stream.length} >>\nstream\n${stream}endstream`);});
  objects[1]=`<< /Type /Pages /Kids [${ids.map(id=>`${id} 0 R`).join(' ')}] /Count ${ids.length} >>`;
  let result='%PDF-1.4\n';const offsets=[0];objects.forEach((object,i)=>{offsets.push(result.length);result+=`${i+1} 0 obj\n${object}\nendobj\n`;});const start=result.length;result+=`xref\n0 ${objects.length+1}\n0000000000 65535 f \n${offsets.slice(1).map(offset=>`${String(offset).padStart(10,'0')} 00000 n \n`).join('')}trailer\n<< /Size ${objects.length+1} /Root 1 0 R >>\nstartxref\n${start}\n%%EOF`;
  return new Blob([result],{type:'application/pdf'});
}

export function printReport(report) {
  const frame = document.createElement('iframe');
  frame.title = 'Cetak Laporan Solo Percetakan';
  frame.setAttribute('aria-hidden', 'true');
  Object.assign(frame.style, {position:'fixed',left:'-10000px',top:'0',width:'794px',height:'1123px',border:'0'});
  const stylesheet = new URL('css/admin-polish.css', document.baseURI).href;
  frame.onload = async () => {
    const doc = frame.contentDocument;
    if (doc.fonts?.ready) await doc.fonts.ready;
    await Promise.all([...doc.images].map(image => image.complete ? Promise.resolve() : new Promise(resolve => { image.onload = resolve; image.onerror = resolve; })));
    frame.contentWindow.addEventListener('afterprint', () => frame.remove(), {once:true});
    frame.contentWindow.focus();
    frame.contentWindow.print();
  };
  frame.srcdoc = `<!doctype html><html lang="id"><head><meta charset="utf-8"><title>Laporan Solo Percetakan ${xml(report.period)}</title><base href="${xml(document.baseURI)}"><link rel="stylesheet" href="${xml(stylesheet)}"><style>@page{size:A4 portrait;margin:10mm}html,body{margin:0;background:#fff;font-family:Arial,sans-serif}.report-preview-paper{margin:0!important;padding:0!important;box-shadow:none!important;width:auto!important;min-width:0!important;min-height:0!important}.report-financial-cards{grid-template-columns:repeat(3,minmax(0,1fr))!important}.report-table-scroll{overflow:visible}.report-detail-table{min-width:0!important;width:100%;font-size:8px!important}.report-detail-table th,.report-detail-table td{padding:6px!important;min-width:0!important}.report-preview-paper th{print-color-adjust:exact;-webkit-print-color-adjust:exact}thead{display:table-header-group}tfoot{display:table-row-group}tr,.report-signatures,.report-financial-cards{break-inside:avoid}h2{break-after:avoid}.report-letterhead{flex-wrap:nowrap!important}.report-signatures{flex-wrap:nowrap!important}</style></head><body><article class="report-preview-paper">${reportHtml(report)}</article></body></html>`;
  document.body.append(frame);
}

export function openReportPreview(report) {
  const dialog=document.createElement('dialog');dialog.className='report-preview-dialog';
  dialog.innerHTML=`<div class="report-preview-toolbar"><div class="report-toolbar-title"><strong>Pratinjau Laporan</strong><span>${xml(report.label)}</span></div><div class="report-toolbar-actions"><details class="report-export-menu"><summary><svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true"><path d="M12 3v12m-4-4 4 4 4-4M5 15v5h14v-5"/></svg>Unduh Laporan</summary><div class="report-export-options"><p>Pilih format dokumen</p><button type="button" data-format="pdf"><span class="report-format-icon format-pdf">PDF</span><span><strong>Dokumen PDF</strong><small>Siap dicetak &middot; .pdf</small></span></button><button type="button" data-format="docx"><span class="report-format-icon format-word">W</span><span><strong>Microsoft Word</strong><small>Dokumen dapat diedit &middot; .docx</small></span></button><button type="button" data-format="xlsx"><span class="report-format-icon format-excel">X</span><span><strong>Microsoft Excel</strong><small>Data dalam lembar kerja &middot; .xlsx</small></span></button></div></details><button type="button" class="report-print-button" data-print><svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true"><path d="M7 8V3h10v5M7 17H4V9h16v8h-3M7 14h10v7H7z"/><path d="M17 11h1"/></svg>Cetak</button><button type="button" class="report-close-button" data-close aria-label="Tutup pratinjau" title="Tutup pratinjau">&#215;</button></div></div><div class="report-preview-canvas"><div class="report-preview-paper">${reportHtml(report)}</div></div>`;
  document.body.append(dialog);dialog.querySelector('[data-close]').onclick=()=>dialog.close();dialog.addEventListener('close',()=>dialog.remove(),{once:true});
  dialog.addEventListener('click',event=>{const format=event.target.closest('[data-format]')?.dataset.format;if(!format)return;const factory={pdf:reportPdf,docx:reportWord,xlsx:reportExcel};const type={pdf:'application/pdf',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document',xlsx:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'};const blob=new Blob([factory[format](report)],{type:type[format]});const url=URL.createObjectURL(blob);const link=document.createElement('a');link.href=url;link.download=`laporan-solo-percetakan-${report.period}.${format}`;document.body.append(link);link.click();link.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);});
  dialog.showModal();
  dialog.querySelector('[data-print]').onclick = () => printReport(report);
  const menu = dialog.querySelector(".report-export-menu");
  dialog.addEventListener("click", event => {
    if (!menu.contains(event.target) || event.target.closest("[data-format]")) menu.open = false;
  });
  dialog.addEventListener("cancel", event => { if (menu.open) { event.preventDefault(); menu.open = false; menu.querySelector("summary").focus(); } });
}
