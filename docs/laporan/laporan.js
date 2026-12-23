const API_KEY = 'AIzaSyD-5VrmBNip4uDkiZ09WOQiYz_1eFR5vCc';
const PROJECT = 'kasin-391db';
const isi = document.getElementById('isi');
// Isi laporan ditulis HP orang lain, jadi jangan dipercaya: angka lewat num(), teks lewat esc().
const num = n => Number.isFinite(Number(n)) ? Number(n) : 0;
const rp = n => 'Rp' + new Intl.NumberFormat('id-ID').format(num(n));
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const warna = n => '#' + ((n >>> 0) & 0xFFFFFF).toString(16).padStart(6, '0');
const svgUri = svg => 'data:image/svg+xml;base64,' + btoa(unescape(encodeURIComponent(svg)));
const tgl = s => new Date(s + 'T00:00:00').toLocaleDateString('id-ID', { day:'numeric', month:'short' });

function gagal(judul, sub) {
  isi.innerHTML = `<div class="pesan"><h1>${esc(judul)}</h1><p class="kecil">${esc(sub)}</p></div>`;
}

async function muat() {
  const kode = new URLSearchParams(location.search).get('k');
  KODE = kode || '';
  if (!kode || !/^[a-z0-9]{6,40}$/.test(kode)) return gagal('Link tidak lengkap', 'Minta link laporan terbaru ke bendahara.');
  let r;
  try {
    r = await fetch(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents/laporan/${kode}?key=${API_KEY}`);
  } catch (e) { return gagal('Tidak bisa terhubung', 'Cek koneksi internet lalu muat ulang.'); }
  if (r.status === 404) return gagal('Laporan tidak ditemukan', 'Mungkin link sudah dimatikan bendahara.');
  if (!r.ok) return gagal('Laporan belum bisa dibuka', 'Coba lagi beberapa saat lagi.');
  const doc = await r.json();
  // Grup yang dimatikan: dokumennya dikosongkan bendahara.
  if (doc.fields?.isi?.stringValue === '') return gagal('Laporan tidak ditemukan', 'Grup online ini sudah dimatikan bendahara.');
  let d;
  try { d = JSON.parse(doc.fields.isi.stringValue); } catch (e) { return gagal('Laporan rusak', 'Minta bendahara memperbarui laporan.'); }
  tampil(d);
}

let KODE = '';
function salinKode(t) {
  navigator.clipboard?.writeText(KODE).then(() => { t.textContent = 'Kode disalin ✓'; });
}

function tampil(d) {
  const android = /Android/i.test(navigator.userAgent);
  const fallback = encodeURIComponent(location.origin + '/kaskuy/');
  const buka = `intent://gabung?k=${KODE}#Intent;scheme=kaskuy;package=id.kaskuy.app;S.browser_fallback_url=${fallback};end`;
  const gabung = `
    <div class="kartu warna ungu">
      <div style="font-weight:700;font-size:18px">Kamu anggota grup ini?</div>
      <div class="kecil">Gabung di aplikasi Kaskuy biar bisa konfirmasi bayar dari HP sendiri.</div>
      <div class="kode" style="margin-top:8px">${esc(KODE)}</div>
      <div class="gabung">
        ${android ? `<a class="tombol" href="${buka}">Buka di aplikasi</a>` : ''}
        <button class="tombol garis" id="salin">Salin kode</button>
      </div>
      <div class="kecil" style="margin-top:8px">Di aplikasi: Aku anggota, mau gabung grup → tempel kodenya.</div>
    </div>`;
  document.title = `Laporan ${d.grup} · Kaskuy`;
  const satuan = d.periode === 'mingguan' ? 'minggu' : 'bulan';
  const diperbarui = new Date(d.diperbarui).toLocaleString('id-ID', { day:'numeric', month:'long', hour:'2-digit', minute:'2-digit' });
  const target = num(d.target) > 0 ? `
    <div class="kecil" style="margin-top:8px">${num(d.persenTarget)}% dari target ${esc(d.namaTarget || '')} ${rp(d.target)}</div>
    <div class="bilah"><div style="width:${Math.max(0, Math.min(100, num(d.persenTarget)))}%"></div></div>` : '';
  const kepala = d.labelPeriode.map(l => `<th>${esc(l)}</th>`).join('');
  const anggota = d.anggota.map(a => `<tr>
      <td>${a.svg ? `<img class="avatar" alt="" src="${svgUri(a.svg)}">` : `<span class="avatar" style="background:${warna(a.warna)}">${esc(String(a.nama || '?')[0].toUpperCase())}</span>`}${esc(a.nama)}</td>
      ${a.iuran.map(v => `<td>${v === null ? '<span class="kecil">–</span>' : v ? '<span class="titik lunas">✓</span>' : '<span class="titik belum"></span>'}</td>`).join('')}
    </tr>`).join('');
  const transaksi = d.transaksi.length ? d.transaksi.map(t => `<div class="baris">
      <div><div>${esc(t.catatan || (t.jenis === 'masuk' ? 'Pemasukan' : 'Pengeluaran'))}</div><div class="kecil">${esc(tgl(t.tanggal))}</div></div>
      <div class="${t.jenis === 'masuk' ? 'masuk' : 'keluar'}">${t.jenis === 'masuk' ? '+' : '−'}${rp(t.nominal)}</div>
    </div>`).join('') : '<p class="kecil">Belum ada transaksi.</p>';

  isi.innerHTML = `
    <span class="chip">LAPORAN KAS</span>
    <h1>${esc(d.grup)}</h1>
    <p class="kecil">Diperbarui ${esc(diperbarui)} · iuran ${rp(d.iuran)}/${satuan}</p>
    <div class="kartu warna lime">
      <div class="kecil">Saldo kas sekarang</div>
      <div class="angka">${rp(d.saldo)}</div>${target}
    </div>
    <div class="grid">
      <div class="kartu warna langit"><div class="kecil">Masuk bulan ini</div><div class="angka">${rp(d.masukBulanIni)}</div></div>
      <div class="kartu warna pink"><div class="kecil">Keluar bulan ini</div><div class="angka">${rp(d.keluarBulanIni)}</div></div>
      <div class="kartu warna kuning"><div class="kecil">Belum bayar ${satuan} ini</div><div class="angka">${num(d.belumBayar)} orang</div></div>
      <div class="kartu warna ungu"><div class="kecil">Streak lunas</div><div class="angka">${num(d.streak)} ${satuan}</div></div>
    </div>
    <h2>Iuran</h2>
    <div class="kartu"><table><thead><tr><th>Nama</th>${kepala}</tr></thead><tbody>${anggota}</tbody></table></div>
    <h2>Transaksi terbaru</h2>
    <div class="kartu">${transaksi}</div>
    ${gabung}
    <footer class="kecil">Dibuat dengan Kaskuy, aplikasi kas grup.<br>Halaman ini hanya bisa dilihat oleh yang punya link.</footer>`;
  document.getElementById('salin').addEventListener('click', e => salinKode(e.currentTarget));
}

muat();
