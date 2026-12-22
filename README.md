# Altın Kırılma Botu (MT5)

Fiyatın üstüne Buy Stop, altına Sell Stop koyar. Biri açılınca diğerini siler, stop loss'u kârda takip ettirir.

## Kurulum
1. Bilgisayarda MT5'i aç, demo hesaba gir.
2. **Dosya > Veri Klasörünü Aç > MQL5 > Experts** içine `AltinKirilmaBot.mq5` dosyasını koy.
3. Dosyaya çift tıkla (MetaEditor açılır), **F7** ile derle. "0 errors" yazmalı.
4. MT5'te **yeni bir** altın grafiği aç. Diğer botun grafiğine koyma, onu siler.
5. Botu grafiğe sürükle, "Algo Trading" iznini ver.

## Önce geçmiş test
**Ctrl+R** > AltinKirilmaBot > altın sembolü > M5 > son 6-12 ay > "Every tick based on real ticks" > 3000 USD.

## Önemli ayarlar
| Ayar | Varsayılan | Anlamı |
|---|---|---|
| InpRiskPercent | 1.0 | İşlem başına risk (%) |
| InpDailyLossPct | 3.0 | Günlük zarar limiti (%) |
| InpMaxTradesDay | 10 | Günde en fazla işlem |
| InpMaxSpreadPct | 15 | Spread, stop mesafesinin bu yüzdesini aşarsa işlem yok |
| InpStartHour / InpEndHour | 9 / 21 | Çalışma saatleri (sunucu saati) |
| InpNewsMode | false | Sadece haber saatinde çalışır |
| InpMagic | 26122201 | Diğer bottan farklı olmalı |
| InpAllowReal | false | Gerçek hesapta çalışma izni |

Kâr garantisi yoktur. Sert hareketlerde kayma yüzünden zarar planlanandan büyük olabilir.
