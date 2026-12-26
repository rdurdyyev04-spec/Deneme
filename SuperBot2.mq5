//+------------------------------------------------------------------+
//| SuperBot2.mq5  (2 numarali bot)                                  |
//| SuperBot ile ayni kurallar, ama lot bakiyeyle birlikte buyur.    |
//| Giris : fiyat son 4 saatin tepesini gecerse AL, dibini gecerse   |
//|         SAT.                                                     |
//| Cikis : hedef yok. Stop fiyatin arkasindan gelir.                |
//| Lot   : bakiyedeki her InpBalancePer001 dolar icin 0.01 lot.     |
//|         Bakiye buyudukce lot buyur, kuculdukce kuculur.          |
//|         Bir islemde en fazla InpMaxLot.                          |
//| Ekleme: acik islemde risk kalmadiysa ve trend suruyorsa ayni     |
//|         yone yeni islem ekler.                                   |
//+------------------------------------------------------------------+
#property version "1.00"
#include <Trade/Trade.mqh>

input ulong  InpMagic         = 26122702;  // Bot numarasi (diger botlardan farkli olmali)
input bool   InpAllowReal     = false;     // Gercek hesapta calismaya izin ver
input double InpBalancePer001 = 500.0;     // Bakiyedeki her bu kadar dolar icin 0.01 lot
input double InpMaxLot        = 1.0;       // Bir islemde en fazla lot
input int    InpMaxPositions  = 3;         // Ayni anda en fazla islem
input double InpDailyLossPer001 = 30.0;    // Gunluk zarar limiti: her 0.01 lot icin bu kadar dolar
input int    InpMaxTradesDay  = 20;        // Gunde en fazla islem
input int    InpChannelBars   = 48;        // Kac mumun tepesi/dibi (48 mum = 4 saat)
input double InpStopAtr       = 2.0;       // Ilk stop mesafesi (x ATR)
input double InpTrailAtr      = 10.0;      // Stop fiyati bu mesafeden takip eder (x ATR)
input double InpMinStop       = 2.0;       // En kucuk stop mesafesi (dolar)
input double InpMaxStop       = 40.0;      // Stop bundan uzaksa islem yok (dolar)
input double InpMaxSpread     = 0.50;      // Spread bundan buyukse islem yok (dolar)
input int    InpStartHour     = 1;         // Baslangic saati (sunucu saati)
input int    InpEndHour       = 23;        // Bitis saati (sunucu saati)
input int    InpDayCloseMin   = 50;        // Bitis saatinde bu dakikada acik islemleri kapat
input int    InpFridayStop    = 20;        // Cuma bu saatten sonra yeni islem yok
input int    InpFridayClose   = 21;        // Cuma kapatma saati (sunucu saati)

#define BOT_TF     PERIOD_M5
#define ATR_PERIOD 14

CTrade   trade;
int      atrHandle  = INVALID_HANDLE;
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
      Alert("SuperBot2 su an sadece demo hesapta calisir (InpAllowReal = false).");
      return(INIT_FAILED);
   }
   if(InpBalancePer001 <= 0 || InpMaxLot <= 0 || InpMaxPositions < 1 || InpDailyLossPer001 <= 0 || InpMaxTradesDay < 1 ||
      InpChannelBars < 2 || InpStopAtr <= 0 || InpTrailAtr <= 0 || InpMinStop <= 0 ||
      InpMaxStop <= InpMinStop || InpMaxSpread <= 0)
   {
      Alert("SuperBot2: ayarlar hatali, degerler sifirdan buyuk olmali.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Alert("Uyari: hesap hedging degil. Ayni sembolde baska bot calisirsa islemler karisir.");
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Alert("Uyari: SuperBot2 altin icin yazildi, grafik: ", _Symbol);

   atrHandle = iATR(_Symbol, BOT_TF, ATR_PERIOD);
   if(atrHandle == INVALID_HANDLE)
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
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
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

   // 1) Gun sonu ve cuma: acik islemleri kapat
   bool dayEnd = (t.hour * 60 + t.min >= InpEndHour * 60 + InpDayCloseMin);
   bool friEnd = (t.day_of_week == 5 && t.hour >= InpFridayClose);
   if(positions > 0 && (dayEnd || friEnd))
   {
      ClosePositions();
      ShowStatus("Gun sonu, islemler kapatildi");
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

   double atr = 0;
   if(!GetAtr(atr))
      return;

   // 3) Acik islemlerin stopunu fiyatin arkasindan getir
   if(positions > 0)
      TrailPositions(atr);
   else
      GlobalVariablesDeleteAll(GvPrefix());

   // 4) Yeni islem acmaya uygun mu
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
   if(dayClosed <= -DayLossLimit())
   {
      ShowStatus("Gunluk zarar limiti doldu, yarin devam");
      return;
   }
   if(bar - iTime(_Symbol, BOT_TF, 1) > 600)   // piyasa yeni acildi, bosluk var
   {
      ShowStatus("Piyasa yeni acildi, bekliyor");
      return;
   }

   // 5) Sinyal
   int dir = GetSignal();
   if(dir == 0)
   {
      ShowStatus(positions > 0 ? "Islem acik, stop fiyati takip ediyor" : "Kirilim bekliyor");
      return;
   }
   if(positions >= InpMaxPositions)
   {
      ShowStatus("Sinyal var ama islem siniri dolu");
      return;
   }
   if(positions > 0 && !CanAdd(dir))
   {
      ShowStatus("Sinyal var ama acik islem henuz risksiz degil");
      return;
   }
   OpenTrade(dir, atr);
}

//+------------------------------------------------------------------+
bool GetAtr(double &value)
{
   double buf[1];
   if(CopyBuffer(atrHandle, 0, 1, 1, buf) != 1)    // kapanmis son mum
      return(false);
   value = buf[0];
   return(value > 0);
}

// +1 al, -1 sat, 0 sinyal yok.
// Kapanmis son mumun kapanisi, ondan onceki InpChannelBars mumun
// tepesinin ustundeyse AL, dibinin altindaysa SAT.
int GetSignal()
{
   int need = InpChannelBars + 2;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, BOT_TF, 0, need, r) != need)
      return(0);

   double c  = r[1].close;     // r[1] = kapanmis son mum
   double hh = r[2].high;
   double ll = r[2].low;
   for(int i = 3; i <= InpChannelBars + 1; i++)
   {
      hh = MathMax(hh, r[i].high);
      ll = MathMin(ll, r[i].low);
   }
   if(c > hh)
      return(1);
   if(c < ll)
      return(-1);
   return(0);
}

// Yeni islem eklenebilir mi: butun acik islemler ayni yonde ve
// stoplari giris fiyatini gecmis (risk kalmamis) olmali.
bool CanAdd(int dir)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!IsMyPosition(ticket))
         continue;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      bool   buy  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(buy && (dir < 0 || sl < open))
         return(false);
      if(!buy && (dir > 0 || sl <= 0 || sl > open))
         return(false);
   }
   return(true);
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

string GvPrefix()
{
   return("SB2_" + IntegerToString((long)InpMagic) + "_");
}

string GvKey(ulong ticket)
{
   return(GvPrefix() + IntegerToString((long)ticket));
}

// Bakiyeye gore lot: her InpBalancePer001 dolar icin 0.01 lot.
double BaseLot()
{
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), InpMaxLot);
   if(step <= 0)
      return(0);
   double want = MathFloor(AccountInfoDouble(ACCOUNT_BALANCE) / InpBalancePer001 + 0.0000001) * 0.01;
   double lot  = MathFloor(want / step + 0.0000001) * step;
   lot = MathMin(MathMax(lot, minLot), maxLot);
   return(NormalizeDouble(lot, 2));
}

// Gunluk zarar limiti lotla birlikte buyur
double DayLossLimit()
{
   return(InpDailyLossPer001 * MathMax(BaseLot(), 0.01) / 0.01);
}

// Islem lotu: teminat yetmiyorsa lotu teminata sigacak kadar kucultur
double TradeLot(ENUM_ORDER_TYPE type, double entry)
{
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lot    = BaseLot();
   if(lot <= 0 || step <= 0)
      return(0);

   double margin = 0;
   if(!OrderCalcMargin(type, _Symbol, lot, entry, margin) || margin <= 0)
      return(0);
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.9;
   if(margin > freeMargin)
   {
      lot = MathFloor(lot * freeMargin / margin / step + 0.0000001) * step;
      if(lot < minLot)
      {
         Print("SuperBot2: teminat yetmiyor, islem acilmadi.");
         return(0);
      }
      lot = NormalizeDouble(lot, 2);
   }
   return(lot);
}

void OpenTrade(int dir, double atr)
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

   double dist = MathMax(atr * InpStopAtr, InpMinStop);
   dist = MathMax(dist, MinStopDistance() * 1.2);
   if(dist > InpMaxStop)
   {
      ShowStatus("Stop cok uzak, islem acilmadi");
      return;
   }

   double entry = (dir > 0) ? ask : bid;
   double sl    = NormPrice(entry - dir * dist);
   ENUM_ORDER_TYPE type = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   double lot = TradeLot(type, entry);
   if(lot <= 0)
   {
      ShowStatus("Lot acilamiyor (teminat), islem acilmadi");
      return;
   }

   bool sent = (dir > 0) ? trade.Buy(lot, _Symbol, 0, sl, 0, "SuperBot2")
                         : trade.Sell(lot, _Symbol, 0, sl, 0, "SuperBot2");
   uint code = trade.ResultRetcode();
   if(!sent || (code != TRADE_RETCODE_DONE && code != TRADE_RETCODE_PLACED))
   {
      Print("SuperBot2 islem hatasi: ", trade.ResultRetcodeDescription());
      ShowStatus("Islem acilamadi: " + trade.ResultRetcodeDescription());
      return;
   }

   // Takip mesafesini bu islem icin sakla (giristeki ATR'ye gore sabit kalir)
   ulong ticket = trade.ResultOrder();
   if(ticket > 0)
      GlobalVariableSet(GvKey(ticket), atr * InpTrailAtr);

   statsDirty = true;
   ShowStatus(((dir > 0) ? "AL acildi, lot " : "SAT acildi, lot ") + DoubleToString(lot, 2));
}

// Stopu, son kapanan mumun kapanisindan sabit mesafe geride tutar.
// Stop sadece kar yonunde hareket eder, geri gitmez.
void TrailPositions(double atr)
{
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double c      = iClose(_Symbol, BOT_TF, 1);
   double minD   = MinStopDistance();
   double step   = 10 * _Point;
   if(c <= 0 || ask <= 0 || bid <= 0)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!IsMyPosition(ticket))
         continue;

      string key = GvKey(ticket);
      double td  = 0;
      if(GlobalVariableCheck(key))
         td = GlobalVariableGet(key);
      if(td <= 0)
      {
         td = atr * InpTrailAtr;
         GlobalVariableSet(key, td);
      }

      double sl = PositionGetDouble(POSITION_SL);
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         double newSl = NormPrice(c - td);
         if(newSl > sl + step && newSl < bid - minD)
            trade.PositionModify(ticket, newSl, 0);
      }
      else
      {
         double newSl = NormPrice(c + (ask - bid) + td);
         if((sl <= 0 || newSl < sl - step) && newSl > ask + minD)
            trade.PositionModify(ticket, newSl, 0);
      }
   }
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
   Comment("SuperBot2 calisiyor\n",
           "Durum: ", lastNote, "\n",
           "Siradaki islemin lotu: ", DoubleToString(BaseLot(), 2),
           "  (gunluk zarar limiti: ", DoubleToString(DayLossLimit(), 0), ")\n",
           "Acik islem: ", CountPositions(), "\n",
           "Bugun: ", dayTrades, " islem, kapanan kar/zarar: ",
           DoubleToString(dayClosed, 2), " ", AccountInfoString(ACCOUNT_CURRENCY));
}
//+------------------------------------------------------------------+
