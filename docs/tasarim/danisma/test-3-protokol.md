# Test-3 oyun testi protokolü (IS-032; KR-047/048/049)

2026-10-22, tasarim ajanı (Fable). Temel: `test-2-protokol.md` (aynı klasör; K1-K7 ve gözlem satırları oradan devralındı, burada yalnız yeni/değişen satırlar yazıldı). Paket **henüz kesilmedi**: faz2-int 545e1d6 (US-031a, IS-075, US-053, IS-114, US-050/051/052, IS-113) + test-3 öncesi dalga (US-015, US-027, US-025, US-031b, IS-043, US-023a, IS-057; KR-049). Oyuncular: Mustafa (Türkiye; host + gözlemci) + 2 arkadaş (İsveç; Tailscale, Discord sesli). Hedef **60-80 dk, 6 tur (son ikisi düşebilir)**.

Varsayımlar (koordinatör doğrular, §H): exe oturum boyunca **hiç kapanmaz** (Bir daha / Başka bakkal / Görüş); kayıt dosyası oturum sonunda tek parça yazılır ve `heist.history[]` + `level_started {run, level}` ile koşulara bölünür; F8 zip'i o ana kadarki dökümü içerir (tur sonu "kontrol noktası" olarak kullanılır); F8 oyunu durdurmaz; Görüş düğmesi iş sonu ekranında yalnız host'ta; sis lite Ayarlar'dan da açılabiliyor. Gözlemci ayrı yok → sayım kaynakları test-2'deki gibi **G** (host hafızası + izinli Discord/ekran kaydı), **D** (kayıt dosyaları), **A** (anket), yeni **Z** (F8 zip'leri).

---

## A. Arkadaşlara gönderilecek kısa yönerge (Türkçe)

**Oyundan önce (5 dk, kendi başına, en geç oyundan 1 saat önce)**
1. Zip'i aç; klasörün adındaki sürümü (örn. `faz2-xxxxxxx`) Discord'a yaz — herkeste aynı olacak.
2. `perf_dump.bat`'a çift tıkla: oyun iki kez kendi kendine açılıp kapanır (~1 dk), dokunma. Oluşan iki `perf_…json` dosyasını Mustafa'ya gönder.
3. `oyna.bat`'a çift tıkla, adını yaz (örn. `anna`): oyun açılır. Ana menünün **sağ altındaki sürüm** zip adıyla aynı mı bak, sonra Çık ile kapat. Siyah pencerede `Kayit yazildi: kayit-anna.json` yazıyorsa her şey hazır.

**Oturum günü (Discord sesli; oyunu `oyna.bat` ile aç, aynı adla)**
- Tuşlar: WASD yürü, Shift koş, Ctrl sız, E etkileşim (dokun/basılı tut), Q ikincil, fare bakış, Esc menü (Kontroller + Ayarlar orada). Amaç: parayı al, yakalanmadan minibüse dön. Gerisini oynarken keşfedersin.
- **Turlar arasında oyunu kapatma.** Yeni tur için host "Bir daha" ya da "Başka bakkal"a basar; sen ekranda bekle.
- **Tuhaf gelen anda F8'e bas** (donma, atlama, "haksız yakalandım", kapanmayan menü — ne olursa). Oyun durmaz; bir dosya düşer. Sonra sesli söyle: "F8 bastım, şu oldu".
- Oyun açılınca 'Geçen oyun temiz kapanmadı.' yazıyorsa yanındaki **Logu paketle**'ye bas; o da bir `sorun-*.zip` düşürür.
- Oyun çökerse ya da atılırsan: `oyna.bat` ile yeniden aç, adının sonuna 2 koy (`anna2`), aynı adrese Katıl. İş sürüyorsa ekibe ortadan katılırsın.
- Görev yöneticisinden kapatma; her zaman Esc → Çık ile kapat (yoksa kayıt yazılmaz). oyna.bat'ın açtığı siyah pencereyi de kapatma.

**Oturum sonunda**
- Oyunu Esc → Çık ile kapat. Klasördeki **tüm** `kayit-*.json` (`.onceki` dahil) + `sorun-*.zip` dosyalarını Mustafa'ya gönder.
- Ertesi gün 4 kısa soruya yazılı cevap (host yollar).

## B. Player guide (English, for the Swedish crew)

**Before the session (5 min, on your own, at least 1 hour before)**
1. Unzip the package; post the version in the folder name (e.g. `faz2-xxxxxxx`) in Discord — everyone must have the same one.
2. Double-click `perf_dump.bat`: the game opens and closes twice by itself (~1 min); don't touch it. Send the two `perf_…json` files to Mustafa.
3. Double-click `oyna.bat` (play), type your name (e.g. `anna`): the game opens. Check that the **version in the bottom-right corner** of the main menu matches the zip name, then Quit. If the black window says `Kayit yazildi: kayit-anna.json`, you're ready.

**Session day (Discord voice; start the game with `oyna.bat`, same name)**
- Keys: WASD move, Shift sprint, Ctrl sneak, E interact (tap/hold), Q secondary, mouse to look, Esc menu (Controls + Settings are there). Goal: take the money, get back to the van without being caught. You'll discover the rest while playing.
- **Don't close the game between rounds.** The host presses "Again" or "Another shop"; just wait on the screen.
- **Press F8 the moment something feels wrong** (freeze, jump, "that catch was unfair", a menu that won't close — anything). The game keeps running; a file is saved. Then say out loud: "pressed F8, this happened".
- If the main menu says 'The last game did not close cleanly.', click **Pack the log** next to it — it saves another `sorun-*.zip`.
- If the game crashes or you get kicked: start it again with `oyna.bat`, add 2 to your name (`anna2`), Join the same address. If the job is running you join the crew mid-job.
- Never kill the game from Task Manager; always Esc → Quit (otherwise the log isn't written). Don't close the black window oyna.bat opens either.

**After the session**
- Quit via Esc → Quit. Send **all** `kayit-*.json` files (including `.onceki`) + all `sorun-*.zip` files to Mustafa.
- Next day: 4 short written questions (the host sends them).

---

## C. Koordinatör: tur planı (host = Mustafa)

Ön koşul (oturumdan önce bitmiş olmalı): üç oyuncunun `perf_*_full/lite.json` dosyaları gelmiş ve KR-023 kuralı uygulanmış (full−lite p95 ≥ 2 ms ya da full p95 > 16,7 ms ve lite ≤ 16,7 → o oyuncuya "Ayarlar → düşük grafik aç" denir; mümkünse paket varsayılanı buna göre); üç kişi sürümü Discord'a yazmış ve aynı; `kayit-<ad>.json` oluşmuş.

| Dk | Adım | Harita / kip / geçiş | Ne ölçer |
|---|---|---|---|
| 0-8 | Bağlantı: host "Host ol" (adres kartı), arkadaşlar Katıl. Herkes HUD ping'ini söyler (hedef < 120 ms; `relay` ise not). Host menüde **bir kez F8** basıp zip'in düştüğünü görür. | — | J1, J3, P1 |
| 8-10 | Brifing: yalnız §A tuşları + amaç. Sahip kuralı, pencere, damacana, örtü, hazırlık bedeli **anlatılmaz**. "Yanlış bir şey hissettiğin an F8" tekrar edilir. | — | — |
| 10-18 | **T1** — Hazırlık: herkes minibüste doğar; **BAŞLA'dan önce iki arkadaş 10 sn sokakta yan yana koşar, birbirine bakar** (host izler: J2). Sonra toplanma; host n/m ve "Ekip tamam"ı okuduktan sonra BAŞLA. İş yönlendirmesiz; sorulara "sence?". | store_a, **Çevresel** (varsayılan) | B, L1-L3, F, G, J2 |
| 18-25 | **T2** — iş sonu ekranında host **Görüş → Yönlü**, Bir daha. İstemcilerde "Host görüşü değiştirdi" bildirimi okundu mu sorulur. | store_a, **Yönlü** | H (A/B), C, M1 |
| 25-32 | **T3** — host Görüş → Çevresel, Bir daha (Yönlü iki Çevresel'in ortasında: T2 ↔ T3 kıyası, T1 referans). | store_a, Çevresel | H (A/B), C, F |
| 32-33 | 30 sn oylama: Yönlü mü Çevresel mi? (A5) | — | H3 |
| 33-41 | **T4** — Başka bakkal → store_b, oylamayı kazanan kip. | store_b | K3 (store_b kararı), G4 |
| 41-48 | **T5** — **sessiz taban turu**: Başka bakkal → store_a, kazanan kip. Herkes Discord mikrofonunu kapatır (kanaldan çıkmaz); host "başla" der; iş bitince açılır; 5 dk üst sınır. | store_a, kazanan kip | IS-032 tabanı (KR-049) |
| 48-55 | **T6 (isteğe bağlı, ≥ 8 dk kaldıysa)** — Başka bakkal → Kalabalık saat. İş başladıktan 30 sn sonra bir arkadaş Esc → Ana menü → aynı adrese Katıl (iş ortası katılım, US-031b) — yalnız oturumda doğal bir kopma olmadıysa. | store_a_rush | IS-113 insan verisi, US-031b katılım |
| 55-65 | Grup sohbeti: "Ne oldu?", "En iyi an?", "En kötü an?", "Yarın bir tur daha?" — çözüm tartışması yok. | — | I, K1 |

Her tur sonu ekranında sıra: **(1)** 1 dk sesli anket (§E), **(2)** host F8 (kontrol noktası zip'i), **(3)** gerekiyorsa Görüş, **(4)** Bir daha / Başka bakkal. Turlar arası kural açıklaması yok (öğrenme veriyi bozar). Oturum boyunca exe kapanmazsa 2.4 çıkış kriteri (3 kişi, art arda ≥ 3 koşu, ≥ 2 harita) T2-T4 ile kendiliğinden sağlanır; kim, hangi turda, neden exe'yi yeniden açtı → J3.

Düşme sırası (zaman daralırsa): önce T6, sonra T4 (store_b); T5 sessiz tur KR-049 gereği **kalır** (5 dk tavanlı). 2 oyuncu olursa: T4 ve T6 düşer, görüş A/B yalnız bilgi (K2 emniyeti), T5 kalır.

Neden bu sıra: T1 bozulmamış ilk izlenim + 30 Hz'in kontrollü 10 sn'si; A/B öğrenme eğrisinin dik yerinden sonra ve aynı haritada (Kalabalık saat A/B'ye karıştırılmaz — müşteri ×2 "arkamdan geldi" sayısını kirletir); store_b 4'te (yorgunluk "uzun" hissini şişirir); sessiz tur sona yakın (sinir bozma riski diğer turları kirletmez); Kalabalık saat en sona: kaotik ve eğlenceli kapanış, veri değeri en düşük. Riske attığı: 6 tur + iki F8/anket molası 80 dk'yı aşabilir → düşme sırası yukarıda.

## D. Gözlem formu — yeni ve değişen satırlar (test-2 §2 satırları A-K aynen geçerli)

| # | Satır | T1 | T2 | T3 | T4 | T5 | T6 | Kaynak |
|---|---|---|---|---|---|---|---|---|
| J2 | **Arkadaşının kuklası donup ileri atladı ya da kaydı mı? Kaç kez, ne yaparken (koşu / kapı / yakalanma)?** T1 başı 10 sn koşuda host'un kendi sayımı ayrı yazılır | | | | | | | A + G; D peer başına tükenme sayacı (tampon boş kalma), `peers` RTT |
| J3 | Exe yeniden açan oldu mu (kim, tur, neden: çökme / kopma / donma); US-027 hata metni ne dedi, anlaşıldı mı; yeniden katılım ekibe girdi mi (yuvada doğdu, örtü sağlam, sonuç satırı) | | | | | | | G; D `host_lost`, `log_reason`, ikinci kayıt dosyası; Z |
| L1 | Hazırlık: BAŞLA işareti kaç sn'de bulundu; "nasıl başlıyoruz?" sorusu var mı; n/m sayımı ve "Ekip tamam" fark edildi mi; host "Herkes burada mı?" satırını okudu mu | | | | | | | G; D `heist.prep_at_van`, hazırlık süresi |
| L2 | Hazırlıkta **tanınma** sayısı (kim, nerede: personel bölgesi / oyalanma); "Bakkal seni fark etti" satırı okundu mu; işe tanınmış başlayan "sahip bana takıldı" dedi mi (KR-046 kalibrasyonu) | | | | | | | D `recognized` (hazırlık kaynaklı), `EVENT_PREP_RECOGNIZED`; A |
| L3 | Hazırlık süresi (sn) ve ne yapıldı: keşif (içeri girdi / camdan baktı) mı, minibüste bekleme mi; "hazırlıkta bir şey olmuyor" (GB-14 tekrarı) dendi mi | | | | | | | D hazırlık süresi, `owner.log`; G |
| M1 | Tutulma okunurluğu (US-023a): tutulan kişi ne olduğunu anladı mı ("tutuldum, sayıyor" dedi mi); arkadaşları **nerede** olduğunu bildi mi (kenar oku); "[E] ÇEK" denendi mi, pencere içinde mi; kurtarma başarılı/başarısız | | | | | | | D `player_held` → `player_rescued`/`player_caught` t, `rescues[]`; G; A S2 |
| M2 | "Haksız yakalandım / çoktan geçmiştim" şikâyeti (IS-057); şikâyet anında F8 basıldı mı | | | | | | | A S2; D `player_caught` {by, bayatlık/pay alanı varsa}; Z |
| N1 | Yazı küçük mü? (T1 sonu bir kez; %100 → %125'e geçen oldu mu); Kontroller paneli açıldı mı, ne zaman (brifing yerine geçti mi) | | | | | | | A; G |
| P1 | F8 kullanımı: kim, kaç kez, hangi olayda; zip her ekranda düştü mü (menü / hazırlık / iş / iş sonu / duraklat) | | | | | | | G; Z dosya sayısı |
| Q1 | Sis lite: kim lite'ta oynadı; "kasıyor / takılıyor" şikâyeti; HUD ping aralığı | | | | | | | D `fog_shader`, `peers`; perf dosyaları |
| V1 | Görüş geçişi: istemciler "Host görüşü değiştirdi: Yönlü" bildirimini gördü mü; kip gerçekten değişti mi (T2'de "arkamı göremiyorum" cümlesi ilk kaç sn'de) | | | | | | | G; D koşu başına `vision.mode` (varsa; yoksa yalnız G) |
| T5 | Sessiz tur: sonuç, süre, "en çok ne söylemek istedin?" (3 cümle/oyuncu), yanlış kapı / "şimdi"yi kaçırma sayısı — test-2 aynen | | | | | | | A; D; G |

Doldurma düzeni: tur biter → anket → host yalnız G satırlarını hafızadan yazar (B, D1, E1-2, F2, G4, I, K, L1, M1, N1, P1, V1); D satırları oturum sonrası `tools/kayit_ozet.py kayit-*.json` çıktısından; A1-A2 koşu başına `heist.history[]`.

## E. Tur sonu anketi (her oyuncu, 1 dk, sesli; host yazar)

1. Bu tur ne kadar adildi? 1 (hile gibi) – 5 (hak ettik). — H3
2. Neden yakalandın / bakkal neden bağırdı? Tek cümle; "bilmiyorum" geçerli. "Haksız" dendiyse neden ("çoktan geçmiştim" / "görmemişti"). — C2, G3, H1, M2
3. **Arkadaşının hareketi düzgün göründü mü? 1–5.** 3 ve altıysa: ne yaparken bozuldu (koşu / kapı / yakalanma)? — J2
4. En eğlenceli an? — I1. En sinir bozucu an? — I3/F2/H1/M1
5. (T2 ve T3 sonu) Bu görüş kipi mi, önceki mi? Neden? — H3
6. (T1 sonu, bir kez) Yazılar küçük mü? Esc → Ayarlar'da %125'e geçmek ister misin? — N1
7. (Tutulan oyuncuya, o turda) Tutulduğunu ne zaman anladın; arkadaşların seni nasıl buldu / neden bulamadı? — M1
8. (T5 sonu) Sessizken en çok ne söylemek istedin? Üç şey. — US-019 tekerlek dilimleri

Ertesi gün yazılı (4 soru): bir cümleyle anlat (S1); fark edilme nedenini anladın mı (S4); yarın bir tur daha? (S6); bir şeyi değiştirsen? (S8).

## F. Kayıt: ne nereden

- Oyuncu başına **tek** `kayit-<ad>.json` (oturum boyu exe kapanmadıysa); koşular host dosyasında `heist.history[]` ve `events` içindeki `level_started {run, level, seed}` ile ayrılır (`kayit_ozet.py` bunu yapıyor). İkinci açılış → `kayit-<ad>2.json`, ayrı dosya olarak okunur (J3).
- Host her tur sonunda F8 → `sorun-*.zip` (Z): çökme olursa o ana kadarki koşuların dökümü buradan kurtarılır; ayrıca PNG + sistem bilgisi.
- Perf: oturumdan önce gelen `perf_<PC>_full.json` / `perf_<PC>_lite.json` (`render.frame_ms.p95`, `render.fog_shader`); oturumda `fog_shader` kayıt satırı.
- Alan eşlemesi test-2 §4 aynen; yeni: tükenme sayacı (US-015, peer başına), `heist.prep_at_van`, hazırlık tanınması (`recognized` hazırlık kaynağı), `rescues[]`/`player_held` pencereleri (M1), koşu başına `vision.mode` (V1), `fog_shader` (Q1), yakalamada pay/bayatlık (M2; alan varsa).

## G. Karar kuralları (test-2 K1-K7 geçerli; değişen ve yeni)

- **K2 (görüş varsayılanı) — aynı eşik, yeni mekanizma:** Yönlü varsayılan ⇔ tercih ≥ 2/3 **ve** T2 adalet ≥ 3,5 **ve** H1(T2) − H1(T3) ≤ 1. Aksi hâlde Çevresel varsayılan, Yönlü host seçeneği (artık oturum içinde değiştirilebildiği için "host seçeneği" yeterli, ek kalem yok). V1'de istemciler bildirimi görmediyse ya da kip değişmediyse A/B geçersiz → US-031b hata, A/B test-4'e.
- **K5 (ping önceliği) — KR-049 ile:** T5 tabanı alınır (sessiz araçsız sonuç + süre + "söylemek istediklerim" listesi). H2 ≥ 2 cümle/dk **ve** tur başına ≥ 1 yanlış kapı / "şimdi" kaçırma → US-017..019 P1, tekerlek dilimleri T5 listesinden (ilk 8). H2 < 1/dk ve turlar temiz → ping P2. Asıl kabul (araçlı sessiz ≥ sesli temizin %60'ı) test-4.
- **K8 — 30 Hz (US-015) kabulü:** her oyuncuda J2 ≤ 1/tur **ve** anket S3 ortalaması ≥ 4 → US-015 Bitti, uyarlanır tampon Havuz'da kalır. J2 ≥ 2/tur bir oyuncuda: dökümde o peer'ın tükenme sayacı yüksekse (> 5/dk) → tampon 100 → 150 ms ya da uyarlanır tampon 2.6'ya (P1); sayaç düşük ama şikâyet varsa → ağ değil, çizim (perf p95 / sis full) ya da NPC 15 Hz'e bakılır (Q1 ile birlikte). "Yakalanma anında atladı" ağırlıklıysa → IS-057 ölü hesap gözden geçirilir, tampon değil.
- **K9 — KR-046 kalibrasyonu:** koşuların ≥ %50'sinde ≥ 2 hazırlık tanınması → `prep_recognized_start` 30 → 20. Oturumda hiç hazırlık tanınması yok **ve** L3'te "hazırlıkta bir şey olmuyor" ≥ 1 → hazırlık keşfi okunmuyor: sahibin "Hım?" balonu + bakışını tutma 2.6'da güçlendirilir (kural değişmez). Tanınan oyuncu işte ilk 20 sn'de yakalanıyorsa (≥ 2 kez) → `recognized_start` 30 kalır, bakış tutma süresi kısalır (ceza çift sayılıyor).
- **K10 — Tutulma okunurluğu (US-023a):** tutulma olan turların ≥ 2/3'ünde arkadaşlar nerede olduğunu bildi ve ≥ 1 ÇEK denemesi pencere içinde → US-023a yeterli, US-023 geri kalanı Havuz. "Tutulduğunu bilmiyordum" ≥ 2 → kenar oku + ses (IS-033) 2.5 P1. ÇEK denendi ama "basıyorum olmuyor" → pencere/etkileşim hatası, blocker.
- **K11 — Gecikme payı (IS-057):** M2 "haksız" şikâyeti 0-1 ve dökümde pay ≤ tavan → IS-057 Bitti. ≥ 2 şikâyet ve her birinde F8/döküm yakalama anında oyuncunun kendi görüşünde eşik dışında olduğunu gösteriyorsa → tavan 0,35 → 0,5 sn denemesi; döküm eşik içinde diyorsa → okunurluk (yakalama anı geri bildirimi), pay değil.
- **K12 — Sis varsayılanı (IS-075, KR-023):** perf dosyalarından: herhangi bir makinede full−lite p95 ≥ 2 ms ya da (full > 16,7 ms ve lite ≤ 16,7) → varsayılan lite; aksi hâlde full. Oturumda Q1 "kasıyor" şikâyeti lite'ta da sürüyorsa → sis değil, başka (perf dökümü gerekir).
- **K13 — Yazı ölçeği:** 3 kişiden ≥ 2 "küçük" → varsayılan %125 (ya da 1080p üstünde otomatik). 0-1 → %100 kalır.
- **K14 — 2.4 çıkış kriteri:** T2-T4 üç kişiyle exe kapanmadan oynandı → sağlandı. Yeniden açma oldu: nedeni akış (Bir daha / Başka bakkal / Görüş takıldı) ise kriter **sağlanmadı**, blocker; nedeni ağ/çökme ise kriter sağlandı sayılır, çökme IS-043 zip'iyle ayrı kalem.
- **K15 — Hazırlık akışı (GB-13 kapanışı):** T1'de BAŞLA ipucusuz ≤ 60 sn bulundu ve "nasıl başlıyoruz?" ≤ 1 → IS-114 + US-031a kapanır. > 60 sn ya da ≥ 2 soru → BAŞLA işareti/HUD satırı 2.5'te yeniden (okunurluk), akış değişmez.
- **K16 — Sorun bildir (IS-043):** F8 ≥ 1 kez her ekranda çalıştı ve zip'ler okunur → Bitti. Birinin zip'i düşmediyse ya da oyun F8'de takıldıysa → blocker (test-4 öncesi).
- **K17 — İş ortası katılım (US-031b):** doğal ya da T6'daki kopma-katılma: yuvada doğdu, örtü sağlam, iş sonu satırı var → AC sağlandı; ekip sayısına girmedi / kaçış sayımını bozdu → hata, 2.5'te.
- K1, K3, K4, K6, K7 test-2 §5 aynen (C1/C2 vuruş-kaç, store_b, IS-097/092, örtü B, sahip tepkisi).

## H. Paket kesilmeden önce kontrol listesi (koordinatör)

1. Dalga birleşmiş: US-015, US-027, US-025, US-031a/b, IS-075, IS-043, US-023a, IS-057 faz2-int'te; tam `ci_local` yeşil; PROTOCOL_VERSION son değer; paket adı = menü sağ alttaki sürüm (US-027) — aynı dizge, üçünde de görünür.
2. **`oyna.bat`** (yeni, küçük): ad sorar (`set /p`), `Insiders.exe -- --log-on-exit=kayit-<ad>.json` ile açar; ASCII, cmd kod sayfasına uygun. Yoksa arkadaşlara kısayol-argüman tarifi gerekir (hata kaynağı).
3. `perf_dump.bat` yanında; başlığında KR-023 kuralı (var). Sis lite Ayarlar'dan açılabiliyor mu — yoksa yönergede `--low-gfx` satırı (`oyna.bat`'a ikinci soru).
4. F8: ana menü / hazırlık / iş / iş sonu / duraklat ekranlarının **her birinde** iki pencereli yerel denemede zip düşüyor; zip içindeki döküm o ana kadarki `heist.history` + `events`'i içeriyor (kontrol noktası varsayımı); F8 oyunu durdurmuyor/kapatmıyor; zip adı `sorun-*.zip` ve exe'nin yanında (§A metni buna göre; farklıysa metni düzelt).
5. Kayıt: tek dosyada 6 koşu → `kayit_ozet.py` çok koşulu dosyayı bölüyor; yeni alanlar: tükenme sayacı (peer başına), `heist.prep_at_van`, hazırlık tanınması (iş tanınmasından ayrı sayılıyor — K9 bunsuz ölçülemez), `rescues[]`/`player_held`, **koşu başına `vision.mode`** (V1; şimdilik çıkış anı tek değer — koşu başına yazılmıyorsa A/B doğrulaması yalnız G), `fog_shader`, IS-057 pay/bayatlık alanı (varsa). Özet çıktısına J2/L/M/V satırları.
6. US-031b: iş sonu Görüş düğmesi yalnız host'ta; Bir daha ve Başka bakkal ikisinde de yeni kipi yüklüyor; istemci bildirimi metni texts.csv'de; iki pencerede bir geçiş denenmiş.
7. Harita yolu: Bir daha (store_a) → Başka bakkal (store_b) → Başka bakkal (store_a) → Başka bakkal (store_a_rush) sırası exe kapanmadan iki pencerede denenmiş; ikinci "Başka bakkal"da liste yine 3 haritayı gösteriyor.
8. HUD ping görünür; `peers` RTT dökümde.
9. US-023a görseli (poz + halka + "[E] ÇEK" + kenar oku) ve IS-057 `tres` değerleri (pay formülü, tavan 0,35) pakette.
10. `OKU-BENI.txt` / `READ-ME.txt`: §A ve §B aynen, zip köküne. README Tailscale bölümü değişmedi; arkadaşların tailnet üyeliği hâlâ geçerli (16+ gün geçti).
11. Kayıt/ekran kaydı izni (test-2 K6 madde 2) oturumdan önce Discord'da sorulmuş; host OBS hazır.

## I. Karar gereken (kullanıcıya)

1. T6 Kalabalık saat isteğe bağlı kalsın (öneri: evet; T4-T5 öncelikli). İş ortası katılım denemesi yalnız doğal kopma olmadıysa T6'da (öneri: evet).
2. Discord sesi + host ekran kaydı için arkadaş izni (test-2'den açık; kayıt yoksa H2/I1/J2 kaba sayım).
3. Sis varsayılanı: lite shader (IS-075, 545e1d6) eski test-3 paketinde (69830ad) yok → arkadaşların full/lite ölçümü ancak yeni paketle, oturumdan önceki "ev ödevi"yle gelir (§A adım 2). Öneri: paket varsayılanı **full** kalır, perf dosyaları gelince K12'ye göre o oyuncuya Ayarlar'dan lite dedirtilir; paket varsayılanı test-4'te değişir. Alternatif: perf dosyaları gelene kadar oturum ertelenir (önerilmez).
