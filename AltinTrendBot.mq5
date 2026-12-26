//+------------------------------------------------------------------+
//| AltinTrendBot.mq5                                                |
//| Altin icin trend botu (M5).                                      |
//| 1) Kirilim: fiyat son 4 saatin tepesini/dibini gecerse o yone.   |
//| 2) Geri cekilme: trend varken fiyat ortalamaya donup devam       |
//|    ederse trend yonune.                                          |
//| Her islemde stop loss ve hedef var, zararda lot buyutme yok.     |
//+------------------------------------------------------------------+
#property version "1.00"
#include <Trade/Trade.mqh>

input ulong  InpMagic         = 26122601;  // Bot numarasi (diger bottan farkli olmali)
input bool   InpAllowReal     = false;     // Gercek hesapta calismaya izin ver
input double InpRiskPercent   = 1.0;       // Islem basina risk (bakiyenin %'si)
input double InpMaxLot        = 0.50;      // En buyuk lot
input double InpDailyLossPct  = 3.0;       // Gunluk zarar limiti (%), dolunca yeni islem yok
input int    InpMaxTradesDay  = 15;        // Gunde en fazla islem
input bool   InpUseBreakout   = true;      // Kirilim sinyali acik
input int    InpChannelBars   = 48;        // Kirilim: kac mumun tepesi/dibi (48 = 4 saat)
input double InpBreakStopAtr  = 3.0;       // Kirilim: stop mesafesi (x ATR)
input bool   InpUsePullback   = true;      // Geri cekilme sinyali acik
input int    InpEmaFast       = 20;        // Hizli ortalama
input int    InpEmaMid        = 50;        // Orta ortalama
input int    InpEmaSlow       = 100;       // Yavas ortalama
input int    InpPullBars      = 3;         // Geri cekilme: son kac mum
input double InpPullBufAtr    = 0.5;       // Geri cekilme: stop payi (x ATR)
input double InpRR            = 1.5;       // Hedef = stop mesafesi x bu sayi
input double InpMinStop       = 3.0;       // En kucuk stop mesafesi (dolar)
input double InpMaxStop       = 40.0;      // Stop bundan uzaksa islem yok (dolar)
input double InpMaxSpread     = 0.50;      // Spread bundan buyukse islem yok (dolar)
input int    InpStartHour     = 1;         // Baslangic saati (sunucu saati)
input int    InpEndHour       = 23;        // Bitis saati (sunucu saati)
input int    InpDayCloseMin   = 50;        // Bitis saatinde bu dakikada acik islemi kapat
input int    InpFridayStop    = 20;        // Cuma bu saatten sonra yeni islem yok
input int    InpFridayClose   = 21;        // Cuma kapatma saati (sunucu saati)

#define BOT_TF     PERIOD_M5
#define ATR_PERIOD 14

CTrade   trade;
int      atrHandle  = INVALID_HANDLE;
int      fastHandle = INVALID_HANDLE;
int      midHandle  = INVALID_HANDLE;
int      slowHandle = INVALID_HANDLE;
datetime lastBar    = 0;
datetime statsDay   = 0;
bool     statsDirty = true;
double   dayClosed  = 0;    // bugun kapanan kar/zarar
int      dayTrades  = 0;    // bugun acilan islem
string   lastNote   = "";

//+------------------------------------------------------------------+
int OnInit()
{
   if(!InpAllowReal && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
   {
      Alert("Bu bot su an sadece demo hesapta calisir (InpAllowReal = false).");
      return(INIT_FAILED);
   }
   if(InpRiskPercent <= 0 || InpRiskPercent > 5 || InpMaxLot <= 0 || InpDailyLossPct <= 0 ||
      InpChannelBars < 2 || InpBreakStopAtr <= 0 || InpEmaFast < 1 || InpEmaMid < 1 ||
      InpEmaSlow < 1 || InpPullBars < 1 || InpPullBufAtr < 0 || InpRR <= 0 ||
      InpMinStop <= 0 || InpMaxStop <= InpMinStop || InpMaxSpread <= 0 ||
      (!InpUseBreakout && !InpUsePullback))
   {
      Alert("Ayarlar hatali. Risk 0-5 arasinda, diger degerler sifirdan buyuk olmali.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Alert("Uyari: hesap hedging degil. Diger bot da ayni sembolde calisirsa islemler karisir.");
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Alert("Uyari: bu bot altin icin yazildi, grafik: ", _Symbol);

   atrHandle  = iATR(_Symbol, BOT_TF, ATR_PERIOD);
   fastHandle = iMA(_Symbol, BOT_TF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   midHandle  = iMA(_Symbol, BOT_TF, InpEmaMid,  0, MODE_EMA, PRICE_CLOSE);
   slowHandle = iMA(_Symbol, BOT_TF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   if(atrHandle == INVALID_HANDLE || fastHandle == INVALID_HANDLE ||
      midHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE)
      return(INIT_FAILED);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);

   statsDirty = true;
   ShowStatus("Basladi, yeni mumu bekliyor");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(atrHandle  != INVALID_HANDLE) IndicatorRelease(atrHandle);
   if(fastHandle != INVALID_HANDLE) IndicatorRelease(fastHandle);
   if(midHandle  != INVALID_HANDLE) IndicatorRelease(midHandle);
   if(slowHandle != INVALID_HANDLE) IndicatorRelease(slowHandle);
   Comment("");
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
      statsDirty = true;
}

//+------------------------------------------------------------------+
void OnTick()
{
   UpdateDayStats();

   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int positions = CountPositions();

   // 1) Gun sonu ve cuma: acik islemi kapat
   bool dayEnd = (t.hour * 60 + t.min >= InpEndHour * 60 + InpDayCloseMin);
   bool friEnd = (t.day_of_week == 5 && t.hour >= InpFridayClose);
   if(positions > 0 && (dayEnd || friEnd))
   {
      ClosePositions();
      ShowStatus("Gun sonu, islem kapatildi");
      return;
   }

   // 2) Sadece yeni mum acilinca karar ver
   datetime bar = iTime(_Symbol, BOT_TF, 0);
   if(bar == 0)
      return;
   if(lastBar == 0)          // ilk calisma: mumun ortasinda islem acma
   {
      lastBar = bar;
      return;
   }
   if(bar == lastBar)
      return;
   lastBar = bar;

   if(positions > 0)
   {
      ShowStatus("Islem acik, stop ve hedef bekleniyor");
      return;
   }

   // 3) Islem acmaya uygun mu
   if(t.hour < InpStartHour || t.hour >= InpEndHour)
   {
      ShowStatus("Calisma saati disinda");
      return;
   }
   if(t.day_of_week == 5 && t.hour >= InpFridayStop)
   {
      ShowStatus("Cuma aksami, yeni islem yok");
      return;
   }
   if(dayTrades >= InpMaxTradesDay)
   {
      ShowStatus("Gunluk islem siniri doldu");
      return;
   }
   if(dayClosed <= -AccountInfoDouble(ACCOUNT_BALANCE) * InpDailyLossPct / 100.0)
   {
      ShowStatus("Gunluk zarar limiti doldu, yarin devam");
      return;
   }
   if(bar - iTime(_Symbol, BOT_TF, 1) > 600)   // piyasa yeni acildi, bosluk var
   {
      ShowStatus("Piyasa yeni acildi, bekliyor");
      return;
   }

   // 4) Sinyal
   int    dir  = 0;
   double dist = 0;
   string why  = "";
   if(!GetSignal(dir, dist, why))
   {
      ShowStatus("Sinyal bekliyor");
      return;
   }
   OpenTrade(dir, dist, why);
}

//+------------------------------------------------------------------+
bool GetBuf(int handle, double &value)
{
   double buf[1];
   if(CopyBuffer(handle, 0, 1, 1, buf) != 1)    // kapanmis son mum
      return(false);
   value = buf[0];
   return(true);
}

// dir: +1 al, -1 sat. dist: stop mesafesi (dolar).
bool GetSignal(int &dir, double &dist, string &why)
{
   double atr = 0;
   if(!GetBuf(atrHandle, atr) || atr <= 0)
      return(false);

   int need = (int)MathMax(InpChannelBars, InpPullBars) + 2;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, BOT_TF, 0, need, r) != need)
      return(false);

   double c = r[1].close;     // r[1] = kapanmis son mum

   // Kirilim: kapanis, onceki InpChannelBars mumun tepesinin ustunde / dibinin altinda
   if(InpUseBreakout)
   {
      double hh = r[2].high;
      double ll = r[2].low;
      for(int i = 3; i <= InpChannelBars + 1; i++)
      {
         hh = MathMax(hh, r[i].high);
         ll = MathMin(ll, r[i].low);
      }
      if(c > hh)
      {
         dir = 1;  dist = atr * InpBreakStopAtr;  why = "kirilim";
         return(true);
      }
      if(c < ll)
      {
         dir = -1; dist = atr * InpBreakStopAtr;  why = "kirilim";
         return(true);
      }
   }

   // Geri cekilme: trend var, fiyat hizli ortalamaya dokundu ve trend yonunde kapandi
   if(InpUsePullback)
   {
      double f = 0, m = 0, s = 0;
      if(!GetBuf(fastHandle, f) || !GetBuf(midHandle, m) || !GetBuf(slowHandle, s))
         return(false);

      double lo = r[1].low;
      double hi = r[1].high;
      for(int j = 2; j <= InpPullBars; j++)
      {
         lo = MathMin(lo, r[j].low);
         hi = MathMax(hi, r[j].high);
      }
      if(f > m && m > s && lo <= f && c > f && c > r[1].open && c > r[2].high)
      {
         dir = 1;  dist = (c - lo) + atr * InpPullBufAtr;  why = "geri cekilme";
         return(true);
      }
      if(f < m && m < s && hi >= f && c < f && c < r[1].open && c < r[2].low)
      {
         dir = -1; dist = (hi - c) + atr * InpPullBufAtr;  why = "geri cekilme";
         return(true);
      }
   }
   return(false);
}

//+------------------------------------------------------------------+
double NormPrice(double price)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = _Point;
   return(NormalizeDouble(MathRound(price / tick) * tick, _Digits));
}

double MinStopDistance()
{
   long stops  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return((double)MathMax(stops, freeze) * _Point);
}

double CalcLot(ENUM_ORDER_TYPE type, double entry, double sl)
{
   double loss = 0;
   if(!OrderCalcProfit(type, _Symbol, 1.0, entry, sl, loss) || loss >= 0)
      return(0);

   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = MathMin(InpMaxLot, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
   if(step <= 0)
      return(0);

   double money = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double lot   = MathMin(money / MathAbs(loss), maxLot);

   double margin = 0;
   if(!OrderCalcMargin(type, _Symbol, 1.0, entry, margin))
      return(0);
   if(margin > 0)      // serbest teminatin en fazla yarisini kullan
      lot = MathMin(lot, AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.5 / margin);

   lot = NormalizeDouble(MathFloor(lot / step + 0.0000001) * step, 2);
   if(lot < minLot)
   {
      Print("En kucuk lot bile risk sinirini asiyor, islem acilmadi.");
      return(0);
   }
   return(lot);
}

void OpenTrade(int dir, double dist, string why)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0)
      return;
   if(ask - bid > InpMaxSpread)
   {
      ShowStatus("Spread yuksek, islem acilmadi");
      return;
   }

   dist = MathMax(dist, InpMinStop);
   dist = MathMax(dist, MinStopDistance() * 1.2);
   if(dist > InpMaxStop)
   {
      ShowStatus("Stop cok uzak, islem acilmadi");
      return;
   }

   double entry = (dir > 0) ? ask : bid;
   double sl    = NormPrice(entry - dir * dist);
   double tp    = NormPrice(entry + dir * dist * InpRR);
   ENUM_ORDER_TYPE type = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   double lot = CalcLot(type, entry, sl);
   if(lot <= 0)
   {
      ShowStatus("Lot hesaplanamadi, islem acilmadi");
      return;
   }

   bool sent = (dir > 0) ? trade.Buy(lot, _Symbol, 0, sl, tp, "AltinTrend")
                         : trade.Sell(lot, _Symbol, 0, sl, tp, "AltinTrend");
   uint code = trade.ResultRetcode();
   if(!sent || (code != TRADE_RETCODE_DONE && code != TRADE_RETCODE_PLACED))
   {
      Print("Islem hatasi: ", trade.ResultRetcodeDescription());
      ShowStatus("Islem acilamadi: " + trade.ResultRetcodeDescription());
      return;
   }
   statsDirty = true;
   ShowStatus(((dir > 0) ? "AL acildi (" : "SAT acildi (") + why + ")");
}

//+------------------------------------------------------------------+
bool IsMyPosition(ulong ticket)
{
   return(ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic);
}

int CountPositions()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(IsMyPosition(PositionGetTicket(i)))
         n++;
   return(n);
}

void ClosePositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(IsMyPosition(ticket))
         trade.PositionClose(ticket);
   }
}

//+------------------------------------------------------------------+
void UpdateDayStats()
{
   datetime now = TimeCurrent();
   datetime day = now - now % 86400;
   if(day != statsDay)
   {
      statsDay   = day;
      statsDirty = true;
   }
   if(!statsDirty)
      return;
   if(!HistorySelect(day, now + 86400))
      return;

   dayClosed = 0;
   dayTrades = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol ||
         (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != InpMagic)
         continue;
      dayClosed += HistoryDealGetDouble(deal, DEAL_PROFIT) +
                   HistoryDealGetDouble(deal, DEAL_SWAP) +
                   HistoryDealGetDouble(deal, DEAL_COMMISSION);
      if(HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN)
         dayTrades++;
   }
   statsDirty = false;
}

// Grafigin sol ustune botun ne yaptigini yazar
void ShowStatus(string note)
{
   lastNote = note;
   Comment("AltinTrendBot calisiyor\n",
           "Durum: ", lastNote, "\n",
           "Bugun: ", dayTrades, " islem, kapanan kar/zarar: ",
           DoubleToString(dayClosed, 2), " ", AccountInfoString(ACCOUNT_CURRENCY));
}
//+------------------------------------------------------------------+
