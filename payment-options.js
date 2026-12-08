export const STORE_ADDRESS = 'Ojat poly/percetakan, Jl. Pedati 1 No.51, RT.14/RW.10, Bidara Cina, Jatinegara, Jakarta Timur, DKI Jakarta 13330';
export const EAST_JAKARTA_MINIMUM = 0;
export function jakartaShippingFee(region) {
  if (region === 'Jakarta Timur') return 0;
  if (['Jakarta Barat', 'Jakarta Utara', 'Jakarta Selatan'].includes(region)) return 3500;
  return null;
}
export function withPaymentOptions(items = []) {
  const result = items.map(item => ({ ...item }));
  for (const [name, type] of [['BCA','transfer_bank'],['BRI','transfer_bank'],['BNI','transfer_bank'],['Mandiri','transfer_bank'],['ShopeePay','e_wallet'],['OVO','e_wallet'],['GoPay','e_wallet']]) {
    if (!result.some(item => item.name.toLowerCase() === name.toLowerCase())) {
      result.push({ id: `setup-${name.toLowerCase()}`, name, type, code: '', status: 'Nonaktif', mode: 'manual' });
    }
  }
  return result;
}
