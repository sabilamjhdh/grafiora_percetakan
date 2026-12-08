// Rank by distinct paid orders, not the number of design rows or pack contents.
export function bestSellingProducts(orders = [], products = []) {
 const catalogue=new Map(products.map(product=>[String(product.id),product]));
 const totals=new Map(),seenOrders=new Set();
 for(const order of orders) {
  if(order.status==='Dibatalkan'||order.paymentStatus==='Dibatalkan')continue;
  if(!(Number(order.paidAmount)>0 || ['Sudah Bayar DP','Lunas'].includes(order.paymentStatus)))continue;
  if(!order.id || seenOrders.has(String(order.id)))continue;
  seenOrders.add(String(order.id));
  const items=Array.isArray(order.items)&&order.items.length?order.items:[{productName:order.product}];
  const inOrder=new Map();
  for(const item of items) {
   const custom=item.productId==='store-custom';
   const product=custom?null:catalogue.get(String(item.productId));
   const name=product?.name || item.productName || item.name || (items.length===1?order.product:null);
   if(!name)continue;
   const id=custom?'custom:'+String(name).trim().toLowerCase():item.productId?String(item.productId):'name:'+String(name).trim().toLowerCase();
   if(!inOrder.has(id))inOrder.set(id,{id,name:String(name)});
  }
  for(const [id,product] of inOrder) {
   const current=totals.get(id)||{...product,orderCount:0};current.orderCount++;totals.set(id,current);
  }
 }
 return [...totals.values()].sort((a,b)=>b.orderCount-a.orderCount || a.name.localeCompare(b.name,'id'));
}
