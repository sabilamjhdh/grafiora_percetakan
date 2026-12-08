export function loginErrorMessage(error) {
  const message=String(error?.message||'');
  const code=error?.supabaseCode||error?.code;
  if(code==='invalid_credentials'||/invalid login credentials|invalid_credentials/i.test(message))return 'Email atau password salah. Silakan periksa kembali.';
  if(code==='email_not_confirmed'||/email not confirmed/i.test(message))return 'Email Anda belum dikonfirmasi. Silakan periksa email dan aktifkan akun terlebih dahulu.';
  if(error?.status===429||/rate.limit|too many requests/i.test(message))return 'Terlalu banyak percobaan login. Tunggu beberapa saat, lalu coba kembali.';
  if(error?.status===0||/network|failed to fetch|tidak dapat dihubungi/i.test(message))return 'Koneksi bermasalah. Periksa internet Anda, lalu coba kembali.';
  if(/akun.*(nonaktif|tidak aktif)|dinonaktifkan/i.test(message))return 'Akun Anda tidak aktif. Silakan hubungi admin.';
  return 'Login belum berhasil. Silakan coba kembali beberapa saat lagi.';
}
