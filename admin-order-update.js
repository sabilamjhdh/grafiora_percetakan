const mutable = new Set(['status','paymentStatus','paymentMethod','paymentProof','paymentEvidenceId','paymentRejectionReason']);
export function adminOrderUpdate(orders, id, patch) {
  const original = orders.find(order => order.id === id);
  if (!original) throw new Error('Pesanan tidak ditemukan. Muat ulang data.');
  for (const key of Object.keys(patch)) if (!mutable.has(key)) throw new Error(`Kolom pesanan tidak boleh diubah: ${key}`);
  return [{ ...original, ...patch }];
}
