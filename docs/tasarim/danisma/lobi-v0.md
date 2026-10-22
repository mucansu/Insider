# Fable danışması — US-031 Lobi v0 kapsamı (dilim 2.5, KR-047)

2026-10-22, tasarim ajanı (Fable). Okunanlar: rahatlik-ux.md §3/§7 UX-7, GDD §3/§4.3/§11, KR-044..047, GB-13/GB-14, faz2-int 69830ad kodu (ui/main_menu.gd, ui/pause_menu.gd, ui/invite_panel.gd, ui/heist_end.gd, ui/hud.gd, autoload/game.gd hazırlık/el sıkışma/geç katılım yolları), i18n/texts.csv. Oyunu oynayamıyorum; yargılar akış ve koddan.

## 1. UX-7'nin durumu: ayrı bekleme odası gerekmiyor

| UX-7 parçası | Durum (69830ad) | Bugünkü karşılığı |
|---|---|---|
| Bekleme odası (seviye yüklenmeden ekran) | **Yok — gereksiz** | Hazırlık evresi (US-049): host seviyeye düşer, iş `prep`; katılan hazırlığa iner; sahip/nüfus çalışır (keşif provası, KR-046). Seviye = lobi. |
| Başla | **Var** | Host minibüste E "BAŞLA" (KR-045, IS-114): pembe işaret, HUD satırı, kenar oku, 30 sn hatırlatma |
| Hazır işareti | **Yok** | HUD "ekip %d" yalnız oturumdaki kişi sayısını söyler; host "herkes minibüste mi?" sorusunu Discord'dan çözer |
| Host kuralı: görüş kipi | **Var (yarım)** | Ana menü host kartı (US-011c). `set_vision_mode` yalnız seviye yüklenmeden kabul eder → oturum içinde (Bir daha / Başka bakkal) **değiştirilemez**; A/B için exe/host yeniden |
| Host kuralı: harita | **Var** | Ana menü seçici + iş sonu "Başka bakkal" (US-050) |
| Davet adresi + Kopyala | **Var** | Host kartı + duraklat menüsü (US-026) |
| Kontrol kartı | **Yok** | — (US-030 tuş simgeleri Havuz'da) |
| Geç katılan işin ortasına düşmez | **Yarım** | Hazırlıkta gelen hazırlığa iner (doğru). İş sürerken gelen **işin içine doğar** (yuvada, örtüsü sağlam, sayaca girer); izleyici/bekleme yok |
| Bir daha / Lobiye dön / Ayrıl | **Var** | İş sonu: Bir daha, Başka bakkal, Menü (US-012/050/051) |
| 3 sn geri sayım, sohbet | Yok | Gerekmez: herkes zaten minibüste; sohbet Discord |

Sonuç: **Lobi v0 = hazırlık evresinin cilası**, yeni ekran yok. Gerekçe: GB-13/14 akışın "ekran/exe değiştirmeden bağlan → iş → sonuç → bir daha" dönmesini istiyor (faz2-yeniden-kesim §Flow); ayrı oda bu zinciri bir ekranla böler ve Faz 5 Steam lobisiyle iki kez yazılır (rahatlik-ux R3). Riski: "hazır" hissi fiziksel toplanmaya dayanır; 1 oyuncu dükkânda oyalanırken host bekler — bunu AC1 kapatır.

## 2. Kalan asgari kapsam (oyuncu gözünden AC)

**AC1 — Minibüste n/m (Hazır'ın karşılığı).** Hazırlıkta her peer'ın HUD hazırlık satırı "Minibüste 2/3" yazar (kaçış bölgesi içindeki oyuncu / oturumdaki oyuncu); host'un BAŞLA istemi "Herkes burada mı? 2/3 · [E] BAŞLA", n = m olunca "[E] BAŞLA" + host'a tek seferlik "Ekip tamam" bildirimi. Eksikken de basılabilir (host kararı, UX-7'deki gibi). Sayım her peer'da çoğaltılan konumlardan yerel hesaplanır (yeni RPC yok; gösterim amaçlı, ±1 kare fark kabul). Ölçüt: 0/150 ms senaryoda c1 bölgeye girince ≤ 0,5 sn içinde iki peer'da da döküm `heist.prep_at_van` = 2; bölgeden çıkınca 1. Neden: GB-13'ün "toplandık ama…" anı; Discord'suz "herkes burada" bilgisi. Risk: dükkân içinde takılan tanınma yiyen oyuncu (KR-046) sayıyı düşük tutar — bu istenen baskıdır.

**AC2 — Görüş kipi oturum içinde değişir (host, iş sonu).** İş sonu ekranında host "Görüş: Çevresel / Yönlü" seçer; Bir daha ya da Başka bakkal ile **bir sonraki** yüklemede herkese uygulanır; istemciler yüklemede "Host görüşü değiştirdi: Yönlü" bildirimi görür; iş sürerken ve hazırlıkta değişmez. Ölçüt: değişiklik sonrası yüklemede üç peer'ın dökümünde `vision.mode` aynı; geç katılan da yeni kipi alır; mevcut `vision_*` senaryoları yeşil. Neden: test-3'te Yönlü/Çevresel A/B (KR §6.5 kararı, K soruları) "exe açmadan 3 koşu" ile ancak böyle yapılır. Risk: sis katmanı kip değişiminde yeniden kurulur — zaten her seviye yüklemesinde kuruluyor; sıralama "kip RPC → doğma" (geç katılım yolundaki gibi) korunmalı.

**AC3 — Geç katılım kuralı yazılı ve sınanmış.** Hazırlıkta gelen hazırlığa iner (bugünkü); iş sürerken gelen **ekibe katılır** (yuvada doğar, örtüsü sağlam, iş sonucunda satırı var, `left` sayılmaz), herkese "X katıldı — iş sürüyor" bildirimi. İzleyici kipi yok (Havuz, Faz 5 açık lobi). Ölçüt: `late_join` senaryosunun `--heist-prep` varyantı (katılan `phase=prep`) + iş sürerken katılım varyantı (katılan `phase=active`, sonuçta kaydı var) 0/150 ms yeşil. Neden: 3 arkadaşta "geç gelen" fiilen **kopup geri gelen**dir (TR↔SE); onu bekletmek işi kaybettirir, oyuna sokmak kurtarır. Risk: iş ortasında giren temiz örtüyle "bedava tanık" olur — kabul (nadir, arkadaş oyunu).

**AC4 — Kontrol kartı (XS, sığarsa).** Duraklat menüsünde "Kontroller" bloğu: 6 satır, klavye | gamepad (hareket, sızma, koş, etkileşim E/tut, Q ikincil, Tab ekip); texts.csv'den, cihaz algılama yok (US-030 Havuz'da). Ölçüt: 1280×720'de taşmasız; gamepad ile gezilir. Neden: hazırlık ölü zamanını öğrenmeye çevirir; test-3'te Faz 2 tuşları (sızma, Q, çanta) ilk kez. Risk: yok; sığmazsa Havuz.

Havuz'a: Hazır düğmesi, 3 sn geri sayım, izleyici kipi, bekleme ekranı, aynı slota yeniden bağlanma (ag-kodu.md G; Faz 3 adayı).

**Boyut ve ajanlar:** toplam **S-M**; iki paket öneririm.
- **US-031a Hazırlık cilası** (S): AC1 + AC4 → arayuz (HUD satırı, istem metni, kontrol kartı) + oynanis XS (kaçış bölgesi "içindekiler" sayımının hazırlıkta her peer'da okunur hale gelmesi; bölge zaten çekilme değerlendirmesi için üyelik tutuyor). Ağ sözleşmesi değişmez, denetci gerekmez.
- **US-031b Oturum içi kurallar + geç katılım** (S): AC2 + AC3 → cekirdek (kip değişim kısıtı "seviye yok" → "iş sürmüyor", yüklemede kip RPC, senaryolar; protokol sürümü değişmeyebilir, `_rpc_vision_mode` mevcut) + arayuz XS (iş sonu seçici, bildirim). Ağ/yetki kalemi → KR-028 denetci PASS.

## 3. Host kuralları nerede

**İş dışında: ana menüde host olurken (var) + iş sonu ekranında (AC2).** Hazırlıkta değil. Neden: hazırlık dünyanın içinde (minibüs, dükkân), kural paneli onu menüye çevirir; kip değişimi herkesin sisini sıfırlar, ortasında olmaz; harita zaten iş sonunda. Kural satırı tek cümle açıklamayla (var: MENU_VISION_HINT). Steam lobisi (Faz 5) bu iki yerin altına "davet" satırı olarak girer, kural yeri değişmez.

## 4. Test-3 öncesi mi, Havuz mu

**US-031a ve US-031b test-3'ten önce; gerisi Havuz.** Neden: test-3'ün iki sorusu doğrudan buna bağlı — "3 kişi exe açmadan art arda 3 koşu" (A/B kip değişimi olmadan 2. koşu yeniden host ister) ve GB-13'ün toplanma/başlama karışıklığı (n/m). Her ikisi küçük ve mevcut yolları kullanıyor. Risk: iki birleşme daha = tam ci_local + yeni paket (KR-047 zaten US-027/025 için bunu istiyor; aynı pakete biner). Sığmazsa öncelik: AC2 > AC1 > AC3 > AC4.

## Karar gereken
1. Lobi v0 = hazırlık cilası, ayrı bekleme odası **yok** (öneri) — Faz 5 Steam lobisine kadar.
2. İş sürerken gelen oyuncu **ekibe katılır** (izleyici yok) — Faz 2 kuralı olarak kabul mü?
3. Görüş kipi A/B'si test-3'te yapılacak mı? Evetse US-031b test-3 öncesi; hayırsa Havuz ve yalnız US-031a.
