const escape = value => String(value ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#039;');
export function testimonialCard(item) {
  const name=item.customer || item.name || 'Pelanggan';
  const rating=Math.min(5,Math.max(0,Number(item.rating)||0));
  const initials=String(name).trim().split(/\s+/).slice(0,2).map(part=>[...part][0]||'').join('').toUpperCase();
  const date=new Date(item.date);
  const label=Number.isNaN(date.getTime())?'':new Intl.DateTimeFormat('id-ID',{day:'numeric',month:'short',year:'numeric',timeZone:'Asia/Jakarta'}).format(date);
  return `<article class="testimonial-card customer-review-card">
    <header class="review-author"><span class="review-avatar" data-review-avatar="${escape(item.id)}" aria-hidden="true">${escape(initials||'P')}</span><div><h3>${escape(name)}</h3><span class="review-customer-label">Pelanggan Solo Percetakan</span></div><span class="review-quote" aria-hidden="true">“</span></header>
    <div class="review-rating" aria-label="${rating} dari 5 bintang"><span aria-hidden="true">${'★'.repeat(Math.round(rating))}${'☆'.repeat(5-Math.round(rating))}</span><strong>${rating.toFixed(1)}<small>/5</small></strong></div>
    <p class="review-comment">${escape(item.comment)}</p>
    ${label?`<footer class="review-date">${escape(label)}</footer>`:''}
  </article>`;
}
