export function memberPoints(orders, customerId) {
  const owned = [...new Map(orders.filter(order => order.id && (!order.customerId || order.customerId === customerId)).map(order=>[order.id,order])).values()];
  const completed = owned.filter(order=>order.status==='Selesai' && order.paymentStatus==='Lunas');
  const earned = completed.length * 25;
  const used = owned.filter(order=>order.status!=='Dibatalkan').reduce((sum,order)=>sum+Math.max(0,Math.floor(Number(order.pointsUsed)||0)),0);
  return {points:Math.max(0,earned-used),earned,used,completed};
}
export function checkoutBenefits(total, balance, usePoints=false) {
  const promotionDiscount=total>500000?Math.round(total*.1):0;
  const pointsUsed=usePoints?Math.min(Math.max(0,Math.floor(balance)),Math.max(0,total-promotionDiscount-1)):0;
  const discount=promotionDiscount+pointsUsed;
  return {promotionDiscount,pointsUsed,discount,afterDiscount:total-discount,dp:Math.ceil((total-discount)/2)};
}
