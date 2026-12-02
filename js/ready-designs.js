import {cardConfig,variantConfig} from './pricing.js';
export function readyDesigns(product) {
  if(Array.isArray(product.readyDesigns))return product.readyDesigns;
  if(product.readyDesignId)return [{id:'legacy',name:product.readyTitle||product.name,qty:product.readyQty,specifications:product.readySpecifications,fileId:product.readyDesignId,fileName:product.readyDesignName,enabled:product.readyEnabled===true}];
  try {
    const card=product.id==='kartu-nama';
    const config=card?cardConfig(product):variantConfig(product);
    const paper=Object.entries(config.materialPrices).find(([,rate])=>rate>0)?.[0];
    const finish=Object.entries(config.finishingPrices).find(([,rate])=>rate!==null&&rate>=0)?.[0];
    if(!paper||!finish)return [];
    return [{id:'default-'+product.id,name:product.name+' Siap Cetak',qty:card?config.defaultQty:1,specifications:{size:card?'9 x 5.5 cm':product.specificationOptions?.size?.[0]||(product.id==='banner'?'100 x 100 cm':'A4'),paper,finish,...(card?{width:9,height:5.5,orientation:'horizontal'}:{})},fileId:null,fileName:`Desain-${product.id}.png`,enabled:true,generated:true}];
  } catch { return []; }
}
export function applyReadyDesign(product,design) {
  if(!design)throw new Error('Desain tidak ditemukan.');
  return {...product,readyTitle:design.name,readyQty:design.qty,readySpecifications:design.specifications,readyDesignId:design.fileId,readyDesignName:design.fileName,readyEnabled:design.enabled,readyExample:design.generated===true};
}

export function readyFavoriteKey(productId,designId) {
  return `ready:${encodeURIComponent(productId)}:${encodeURIComponent(designId)}`;
}
export function parseReadyFavorite(key) {
  if(typeof key!=='string'||!key.startsWith('ready:'))return null;
  const parts=key.split(':');if(parts.length!==3)return null;
  try {const productId=decodeURIComponent(parts[1]),designId=decodeURIComponent(parts[2]);return productId&&designId?{productId,designId}:null;}catch{return null;}
}
