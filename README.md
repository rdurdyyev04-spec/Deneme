# Altın botları (MT5)

Bu depoda dört bot var: **SuperBot** (1 numara), **SuperBot2** (2 numara, lotu bakiyeyle büyütür), **AltinTrendBot** ve **AltinKirilmaBot**. SuperBot ve SuperBot2 sayfanın sonunda.

## AltinKirilmaBot

Fiyatın üstüne Buy Stop, altına Sell Stop koyar. Biri açılınca diğerini siler, stop loss'u kârda takip ettirir.

## Kurulum
1. Bilgisayarda MT5'i aç, demo hesaba gir.
2. **Dosya > Veri Klasörünü Aç > MQL5 > Experts** içine `AltinKirilmaBot.mq5` dosyasını koy.
3. Dosyaya çift tıkla (MetaEditor açılır), **F7** ile derle. "0 errors" yazmalı.
4. MT5'te **yeni bir** altın grafiği aç. Diğer botun grafiğine koyma, onu siler.
5. Botu grafiğe sürükle, "Algo Trading" iznini ver.

## Önce geçmiş test
**Ctrl+R** > AltinKirilmaBot > altın sembolü > M30 > son 6-12 ay > "Every tick based on real ticks" > 3000 USD.

## Önemli ayarlar
| Ayar | Varsayılan | Anlamı |
|---|---|---|
| InpRiskPercent | 1.0 | İşlem başına risk (%) |
| InpDailyLossPct | 3.0 | Günlük zarar limiti (%) |
| InpMaxTradesDay | 10 | Günde en fazla işlem |
| InpTF | M30 | Botun hesap yaptığı zaman dilimi (grafikten bağımsız) |
| InpEntryAtr / InpStopAtr | 1.0 / 2.0 | Emir ve stop mesafesi (x ATR) |
| InpTrailStartAtr / InpTrailAtr | 3.0 / 3.0 | Stop takibinin başlangıcı ve mesafesi (x ATR) |
| InpMaxSpreadPct | 15 | Spread, stop mesafesinin bu yüzdesini aşarsa işlem yok |
| InpMinAtrPct | 0.15 | ATR fiyatın bu yüzdesinden küçükse (piyasa durgun) işlem yok; 0 kapatır |
| InpStartHour / InpEndHour | 1 / 24 | Çalışma saatleri (sunucu saati) |
| InpNewsMode | false | Sadece haber saatinde çalışır |
| InpMagic | 26122201 | Diğer bottan farklı olmalı |
| InpAllowReal | false | Gerçek hesapta çalışma izni |

## Test sonuçları (sürüm 1.10)
Kendi simülatörümde (MT5 Strategy Tester değil), 5000 USD, işlem başı %1 risk, spread 0.25:

| Dönem | Net sonuç | En büyük düşüş |
|---|---|---|
| 2024 | %-9 ile %+8 | %22-32 |
| Ocak 2025 - Mart 2026 | %-3 ile %-16 | %23-28 |
| Mart - Temmuz 2026 | %+28 ile %+35 | %7-9 |
| Temmuz - Aralık 2026 | %+51 ile %+58 | %10 |

Aralıklar, mum içi fiyat yolunun dört farklı rastgele denemesidir. Ayarlar bu verilere bakılarak seçildiği için 2026 sonuçları iyimserdir. Uzun vadeli kâr kanıtlanmış değildir.

Kâr garantisi yoktur. Sert hareketlerde kayma yüzünden zarar planlanandan büyük olabilir.

---

# AltinTrendBot

Trend yönünde işlem açar, M5 mumlarıyla çalışır. İki sinyali var:

1. **Kırılım:** M5 mumu son 4 saatin tepesinin üstünde kapanırsa alış, dibinin altında kapanırsa satış.
2. **Geri çekilme:** Trend varken (20 > 50 > 100 ortalama) fiyat 20 ortalamasına dokunup trend yönünde kapanırsa o yöne işlem.

Her işlemde stop loss ve hedef vardır. Hedef, stop mesafesinin 1,5 katıdır. Aynı anda tek işlem açık olur.

## Kurulum
1. `AltinTrendBot.mq5` dosyasını **Dosya > Veri Klasörünü Aç > MQL5 > Experts** içine koy.
2. MetaEditor'da aç, **F7** ile derle. "0 errors" yazmalı.
3. **Yeni bir** altın grafiği aç ve botu ona sürükle. AltinKirilmaBot'un grafiğine koyma, onu siler.
4. Grafiğin sol üstünde "AltinTrendBot calisiyor" ve botun o an ne yaptığı yazar.

İki bot aynı hesapta birlikte çalışabilir. Geçmişte "Yorum" sütununda `AltinTrend` yazan işlemler bu botundur.

## Önemli ayarlar
| Ayar | Varsayılan | Anlamı |
|---|---|---|
| InpRiskPercent | 1.0 | İşlem başına risk (%) |
| InpDailyLossPct | 3.0 | Günlük zarar bu yüzdeye ulaşınca o gün yeni işlem yok |
| InpMaxTradesDay | 15 | Günde en fazla işlem |
| InpChannelBars | 48 | Kırılım için bakılan mum sayısı (48 mum = 4 saat) |
| InpBreakStopAtr | 3.0 | Kırılım işleminde stop mesafesi (x ATR) |
| InpRR | 1.5 | Hedef = stop mesafesi x bu sayı |
| InpMaxStop | 40 | Stop bu kadar dolardan uzaksa işlem yok |
| InpMaxSpread | 0.50 | Spread bundan büyükse işlem yok |
| InpStartHour / InpEndHour | 1 / 23 | Çalışma saatleri (sunucu saati); 23:50'de açık işlem kapatılır |
| InpAllowReal | false | Gerçek hesapta çalışma izni |

## Test sonuçları (sürüm 1.00)
Kendi simülatörümde (MT5 Strategy Tester değil), 9 Mart - 25 Aralık 2026 arası 5 dakikalık altın fiyatlarıyla, 5000 USD, işlem başı %1 risk, spread 0.25:

| | Sonuç |
|---|---|
| İşlem sayısı | 1517 (günde ortalama 7, en az 1, en çok 15) |
| Kazanan işlem | %45 |
| İşlem başına ortalama | riskin +0,08 katı |
| Bakiye | 5000 -> yaklaşık 15000 USD |
| En büyük düşüş | %27 |
| Arka arkaya en çok zarar | 16 işlem |
| Kârlı ay | 10 ayın 8'i (Nisan %-3, Ekim %-12) |
| Kârlı gün | günlerin %52'si |

Kurallar Mayıs-Eylül verisine bakılarak seçildi. Sonra dokunulmamış Ekim-Aralık verisinde denendi: orada da artıda kaldı ama daha zayıf (işlem başına +0,06).

Bilinmesi gerekenler:
- İşlem başına kazanç küçüktür, bu yüzden maliyete duyarlıdır. Spread 0.60 olursa kazancın yarısından fazlası gider.
- Simülatör 5 dakikalık mumlarla çalışır, mum içindeki hareketi bilmez. Aynı mumda hem stop hem hedef varsa stop sayıldı.
- Ekim ayı gibi zararlı aylar ve uzun zarar serileri olur.

Kâr garantisi yoktur. Önce demo hesapta denenmelidir.

---

# SuperBot

Trend takip botu, M5 mumlarıyla çalışır, sabit lot (varsayılan 0,01) kullanır.

- **Giriş:** M5 mumu son 4 saatin tepesinin üstünde kapanırsa alış, dibinin altında kapanırsa satış.
- **Çıkış:** Hedef yok. İlk stop 2 ATR uzaktadır. Fiyat kâr yönünde gittikçe stop 10 ATR geriden takip eder. İşlem ya stop'ta ya da gün sonunda kapanır.
- **Ekleme:** Açık işlemin stop'u giriş fiyatını geçtiyse (o işlemde risk kalmadıysa) ve yeni kırılım gelirse aynı yöne yeni işlem ekler. Aynı anda en fazla 3 işlem.
- **Günlük fren:** O gün kapanan zarar 30 doları geçerse yeni işlem açmaz.
- Açık işlemleri 23:50'de (sunucu saati) ve cuma 21:00'de kapatır.

## Kurulum
1. `SuperBot.mq5` dosyasını **Dosya > Veri Klasörünü Aç > MQL5 > Experts** içine koy.
2. MetaEditor'da aç, **F7** ile derle. "0 errors" yazmalı.
3. **Yeni bir** altın grafiği aç ve botu ona sürükle. Başka botun grafiğine koyma, onu siler.
4. Grafiğin sol üstünde "SuperBot calisiyor" ve botun o an ne yaptığı yazar.

Geçmişte "Yorum" sütununda `SuperBot` yazan işlemler bu botundur.

## Önemli ayarlar
| Ayar | Varsayılan | Anlamı |
|---|---|---|
| InpLot | 0.01 | Sabit lot |
| InpMaxPositions | 3 | Aynı anda en fazla işlem |
| InpDailyLossUsd | 30 | Günlük zarar bu kadar dolar olunca yeni işlem yok (lotu büyütürsen bunu da büyüt) |
| InpMaxTradesDay | 20 | Günde en fazla işlem |
| InpChannelBars | 48 | Kırılım için bakılan mum sayısı (48 mum = 4 saat) |
| InpStopAtr / InpTrailAtr | 2.0 / 10.0 | İlk stop ve takip mesafesi (x ATR) |
| InpMaxSpread | 0.50 | Spread bundan büyükse işlem yok |
| InpAllowReal | false | Gerçek hesapta çalışma izni |

## Test sonuçları (sürüm 1.10)
Kendi simülatörümde (MT5 Strategy Tester değil), 5 Mayıs 2025 - 25 Aralık 2026 arası (20 ay) 5 dakikalık altın fiyatlarıyla, 0,01 sabit lot, spread 0.25:

| | Sonuç |
|---|---|
| İşlem sayısı | 1765 (günde ortalama 4, en az 1, en çok 10) |
| Toplam | +3994 USD |
| Kazanan işlem | %23 (ortalama kazanç 37 USD, ortalama zarar 8 USD) |
| En büyük düşüş | 436 USD |
| Kârlı ay | 20 ayın 15'i (en kötü ay Ekim 2026: -237 USD) |
| Kârlı çeyrek | 7 çeyreğin 7'si |
| Kârlı gün | günlerin %43'ü (en kötü gün -64, en iyi gün +500 USD) |
| Arka arkaya en çok zarar | 21 işlem |
| Spread 0.60 olursa | toplam +2621 USD |
| Giriş fiyatı kötümser alınırsa | toplam +2826 USD (eski dönem +1471, yeni dönem +1355) |

Sürüm geçmişi:
- 1.00: takip mesafesi 4 ATR. Mart-Aralık 2026'da +2205 USD, ama sonradan indirilen ve hiç bakılmamış Mayıs 2025 - Mart 2026 verisinde sadece +353 USD (düşüş 574 USD).
- 1.10: takip mesafesi 10 ATR. İki dönemde de mesafe genişledikçe sonuç düzeldi (eski dönem +1587, yeni dönem +2406 USD). Bu değer bütün veriye bakılarak seçildi, yani ayrı bir doğrulama dönemi kalmadı; asıl doğrulama demo hesap olacak.

Giriş fiyatı notu: Test verisinde sinyal mumunun kapanışı ile sonraki mumun açılışı arasında çoğu zaman botun lehine küçük bir fark var. Bu fark gerçek brokerde olmayabilir. "Kötümser" satırı, girişi bu ikisinden kötü olanından sayar. Gerçek sonuç büyük ihtimalle iki rakamın arasındadır.

Bilinmesi gerekenler:
- Dört işlemden üçü küçük zararla kapanır. Kâr az sayıda büyük işlemden gelir: kârın yarısı en iyi 10 işlemden geldi. Günlerin çoğu ekside ya da başa baş biter.
- 0,01 lotta geçmişteki en büyük düşüş 436 USD. 100-200 USD'lik gerçek hesap bu düşüşü kaldırmaz.
- Denenip işe yaramadığı için eklenmeyen şeyler: stop avı + MSS girişi, ortalamaya dönüş, üst zaman dilimi trend filtresi, zarar serisinden sonra ara verme, düşük oynaklıkta işlem atlama.

Kâr garantisi yoktur. Önce demo hesapta denenmelidir.

---

# SuperBot2 (2 numaralı bot)

SuperBot ile aynı giriş ve çıkış kuralları. Tek fark lot: sabit değil, bakiyeyle birlikte büyür ve küçülür.

- **Lot:** Bakiyedeki her `InpBalancePer001` dolar için 0,01 lot. Varsayılan 500: 5000 dolarlık hesapta 0,10 lot, bakiye 10000 olunca 0,20 lot.
- **Üst sınır:** Bir işlemde en fazla `InpMaxLot` (varsayılan 1,0 lot).
- **Günlük fren:** Her 0,01 lot için 30 dolar. 0,10 lotta günlük zarar 300 doları geçince yeni işlem açmaz.
- Teminat yetmezse lotu teminata sığacak kadar küçültür.
- Varsayılan olarak sadece demo hesapta çalışır.

SuperBot ile aynı hesapta aynı anda çalıştırılırsa ikisi aynı işlemleri açar, risk üst üste biner.

## Önemli ayar: InpBalancePer001
Sayı küçüldükçe lot büyür: hesap daha hızlı büyür, daha hızlı da biter.

Kendi simülatörümde, 5000 dolarla, 204 farklı başlangıç gününden başlatıp 3 ay sonraki bakiyeye baktım (Mayıs 2025 - Aralık 2026 verisi, kötümser giriş fiyatı):

| Ayar | 5000 dolarda lot | 3 ay sonra ortanca | En kötü | En iyi | 3 ayda zararda biten | Sonunda paranın %80'ini kaybeden |
|---|---|---|---|---|---|---|
| 1000 | 0,05 | 6150 | 3950 | 19000 | %16 | %0 |
| 500 (varsayılan) | 0,10 | 6800 | 3150 | 49000 | %24 | %0 |
| 300 | 0,16 | 6650 | 1600 | 109500 | %32 | %0 |
| 100 | 0,50 | 1250 | 50 | 157000 | %74 | %73 (ortanca 29 günde) |
| 50 | 1,00 | 50 | 50 | 168500 | %77 | %77 (ortanca 9 günde) |

- Lotu 500'ün altına indirmek ortanca sonucu iyileştirmiyor, sadece en iyi ve en kötü ucu açıyor.
- Ayar 100 ve 50, TikTok videolarındaki gibi çalışır: bazı başlangıçlarda hesap 30 katına çıkar, çoğunda biter.
- Varsayılan ayarda (500) hesabın tepe noktasından %60'a kadar düştüğü oldu.
- Bu rakamlar, takip mesafesinin seçildiği aynı veride hesaplandı; canlıda daha kötü olması beklenir.

Denenip eklenmeyen: 1 dakikalık mumlarla çalışan hızlı sürüm. Testte günde 20 işlemle çok kârlı göründü, ama kârın tamamı verideki giriş fiyatı hatasından geliyordu; kötümser girişle sonuç sıfıra indi.

Kâr garantisi yoktur. Demo hesap içindir.


# ScalperBot (scalping botu)

Dosya: `ScalperBot.mq5`. Sık işlem açıp küçük kâr alan bot. Sadece demo hesapta çalışır (`InpAllowReal = false`).

**Kurallar**

- 1 dakikalık mumlara bakar. Fiyat son 60 dakikanın tepesini geçerse SAT, dibini geçerse AL açar (hızlı hareketin geri dönmesini bekler).
- Her sinyalde 3 işlem birden açar, her biri 0,01 lot. Aynı anda en fazla 6 işlem.
- Her işlem 3 dolar kârda kapanır, ters giderse 3 dolar zararda kapanır.
- Yeni işlemi sadece MT5 saatiyle 09:00–13:00 arasında açar (Aşkabat saatiyle kışın 12:00–16:00, yazın 11:00–15:00).
- Günlük zarar 30 doları bulursa o gün durur. Spread 0,35 dolardan büyükse işlem açmaz.
- Açık işlem kalırsa 23:50'de, cuma 21:00'de kapatır.

**Test** (botun kendi kodu, 1 dakikalık geçmiş fiyatlar, 21 Eylül – 25 Aralık 2026, 70 gün, spread 0,25)

| Çalışma saati (MT5) | İşlem | Sonuç |
|---|---|---|
| 01–05 | 3.090 | −1.021 USD |
| 05–09 | 2.892 | −707 USD |
| **09–13 (bottaki ayar)** | **2.991** | **+571 USD** |
| 13–17 | 3.156 | −1.121 USD |
| 17–23 | 3.135 | −898 USD |

09–13 ayarında: günde yaklaşık 43 işlem, işlemlerin %54'ü kazanıyor, 70 günün 40'ı kârlı, en kötü gün −47 USD, en iyi gün +90 USD.
Aylar: Eylül +198, Ekim +249, Kasım +130, Aralık −5. Spread 0,35 olursa toplam +264 USD.

**Bilinmesi gerekenler**

- Test sadece 3 aylık veriyle yapıldı ve en iyi saat aynı veriden seçildi; bu yüzden sonuç iyimser olabilir. Son ay kâr yok.
- 1 dolarlık kâr hedefi de denendi: zarar noktası küçük tutulunca (1–2 dolar) kötümser hesapta zarar etti, çünkü spread her işlemin dörtte birini götürüyor. Bu yüzden hedef ve zarar 3 dolar seçildi.
- Sinyal yönünde (kırılımı takip ederek) scalping bütün saatlerde zarar etti.
- Gerçek derleyicide derlenmedi; kod bir MT5 benzetiminde çalıştırıldı ve Python hesabıyla 997 sinyalin 996'sında aynı sonucu verdi.
