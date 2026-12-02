export function productImageSource(product) {
  const value=product?.imageDataUrl;
  return typeof value==='string' && value.length<=240000 && /^data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(value)?value:'';
}
export async function prepareProductImage(file) {
  if(!file || !['image/jpeg','image/png','image/webp'].includes(file.type))throw new Error('Pilih gambar JPG, PNG atau WebP.');
  if(!file.size || file.size>10485760)throw new Error('Ukuran gambar maksimal 10 MB.');
  const url=URL.createObjectURL(file);
  try {
    const image=new Image();image.src=url;await image.decode();
    if(!image.naturalWidth||!image.naturalHeight||image.naturalWidth*image.naturalHeight>40000000)throw new Error('Dimensi gambar terlalu besar atau tidak valid.');
    const scale=Math.min(1,900/Math.max(image.naturalWidth,image.naturalHeight));
    const canvas=document.createElement('canvas');canvas.width=Math.max(1,Math.round(image.naturalWidth*scale));canvas.height=Math.max(1,Math.round(image.naturalHeight*scale));
    const ctx=canvas.getContext('2d');ctx.fillStyle='#ffffff';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(image,0,0,canvas.width,canvas.height);
    for(const quality of [.85,.7,.55,.4]) { const data=canvas.toDataURL('image/jpeg',quality);if(data.length<=240000)return data; }
    throw new Error('Gambar terlalu kompleks. Pilih gambar dengan ukuran lebih kecil.');
  } catch(error) {throw new Error(error.message||'Gambar tidak dapat dibaca.');}
  finally {URL.revokeObjectURL(url);}
}
