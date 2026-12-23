# Altın Kırılma Botu (MT5)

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
