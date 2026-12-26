//+------------------------------------------------------------------+
//| ScalperBot.mq5  (scalping botu)                                  |
//| Sik islem acar, her islemde kucuk kar alir.                      |
//| Giris : fiyat son 60 dakikanin tepesini gecerse SAT, dibini      |
//|         gecerse AL (hizli hareketin geri donmesini bekler).      |
//| Paket : her sinyalde InpBatch (3) islem birden acar.             |
//| Cikis : her islem InpTakeProfit (3 dolar) karda kapanir.         |
//|         Ters giderse InpStopLoss (3 dolar) zararda kapanir.      |
//| Saat  : yeni islemi sadece InpStartHour - InpEndHour arasinda    |
//|         acar (MT5 saati).                                        |
//| Lot   : sabit InpLot (0.01).                                     |
//+------------------------------------------------------------------+
#property version "1.00"
#include <Trade/Trade.mqh>

input ulong  InpMagic         = 26122704;  // Bot numarasi (diger botlardan farkli olmali)
input bool   InpAllowReal     = false;     // Gercek hesapta calismaya izin ver
input double InpLot           = 0.01;      // Her islemin lotu
input int    InpBatch         = 3;         // Bir sinyalde kac islem acilsin
input int    InpMaxPositions  = 6;         // Ayni anda en fazla islem
input double InpTakeProfit    = 3.00;      // Kar al mesafesi (0.01 lotta 3.00 = 3 dolar)
input double InpStopLoss      = 3.00;      // Zarar kes mesafesi (0.01 lotta 3.00 = 3 dolar)
input int    InpLookback      = 60;        // Kac dakikanin tepesi/dibi
input int    InpStartHour     = 9;         // Yeni islem bu saatten itibaren (MT5 saati)
input int    InpEndHour       = 13;        // Yeni islem bu saate kadar (MT5 saati)
input double InpDailyLossUsd  = 30.0;      // Gunluk zarar limiti (dolar): dolunca o gun durur
input int    InpMaxTradesDay  = 300;       // Gunde en fazla islem
input double InpMaxSpread     = 0.35;      // Spread bundan buyukse islem yok (dolar)
input int    InpCloseHour     = 23;        // Gun sonu: acik islemleri bu saatte kapat (MT5 saati)
input int    InpCloseMin      = 50;        // Gun sonu kapatma dakikasi
input int    InpFridayStop    = 20;        // Cuma bu saatten sonra yeni islem yok
input int    InpFridayClose   = 21;        // Cuma kapatma saati (MT5 saati)

#define BOT_TF PERIOD_M1

CTrade   trade;
datetime lastBar    = 0;
datetime statsDay   = 0;
bool     statsDirty = true;
double   dayClosed  = 0;    // bugun kapanan kar/zarar
int      dayTrades  = 0;    // bugun acilan islem
int      dayWins    = 0;    // bugun karla kapanan islem
int      dayLosses  = 0;    // bugun zararla kapanan islem
string   lastNote   = "";

//+------------------------------------------------------------------+
int OnInit()
{
   if(!InpAllowReal && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
   {
      Alert("ScalperBot su an sadece demo hesapta calisir (InpAllowReal = false).");
      return(INIT_FAILED);
   }
   if(InpLot <= 0 || InpBatch < 1 || InpMaxPositions < InpBatch || InpTakeProfit <= 0 || InpStopLoss <= 0 ||
      InpLookback < 2 || InpDailyLossUsd <= 0 || InpMaxTradesDay < 1 || InpMaxSpread <= 0 ||
      InpStartHour < 0 || InpEndHour > 24 || InpStartHour >= InpEndHour ||
      InpCloseHour < 0 || InpCloseHour > 23 || InpCloseMin < 0 || InpCloseMin > 59)
   {
      Alert("ScalperBot: ayarlar hatali. Degerler sifirdan buyuk, baslangic saati bitis saatinden kucuk olmali.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Alert("Uyari: hesap hedging degil. Bu bot ayni anda birkac islem acar, hedging hesap gerekir.");
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Alert("Uyari: ScalperBot altin icin yazildi, grafik: ", _Symbol);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);

   statsDirty = true;
   ShowStatus("Basladi, yeni mumu bekliyor");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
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
   bool dayEnd = (t.hour * 60 + t.min >= InpCloseHour * 60 + InpCloseMin);
   bool friEnd = (t.day_of_week == 5 && t.hour >= InpFridayClose);
   if(positions > 0 && (dayEnd || friEnd))
   {
      ClosePositions();
      ShowStatus("Gun sonu, islemler kapatildi");
      return;
   }

   // 2) Sadece yeni 1 dakikalik mum acilinca karar ver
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

   // 3) Yeni islem acmaya uygun mu
   if(t.hour < InpStartHour || t.hour >= InpEndHour)
   {
      ShowStatus("Calisma saati disinda, bekliyor");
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
   if(dayClosed <= -InpDailyLossUsd)
   {
      ShowStatus("Gunluk zarar limiti doldu, yarin devam");
      return;
   }
   if(bar - iTime(_Symbol, BOT_TF, 1) > 120)   // piyasa yeni acildi, bosluk var
   {
      ShowStatus("Piyasa yeni acildi, bekliyor");
      return;
   }

   // 4) Sinyal
   int dir = GetSignal();
   if(dir == 0)
   {
      ShowStatus(positions > 0 ? "Islem acik, kar/zarar noktasini bekliyor" : "Sinyal bekliyor");
      return;
   }
   if(positions + InpBatch > InpMaxPositions)
   {
      ShowStatus("Sinyal var ama islem siniri dolu");
      return;
   }
   if(positions > 0 && !SameDirection(dir))
   {
      ShowStatus("Sinyal var ama ters yonde acik islem var");
      return;
   }
   OpenBatch(dir);
}

//+------------------------------------------------------------------+
// +1 al, -1 sat, 0 sinyal yok.
// Kapanmis son mumun kapanisi, ondan onceki InpLookback mumun
// tepesinin ustundeyse SAT, dibinin altindaysa AL.
int GetSignal()
{
   int need = InpLookback + 2;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, BOT_TF, 0, need, r) != need)
      return(0);

   double c  = r[1].close;     // r[1] = kapanmis son mum
   double hh = r[2].high;
   double ll = r[2].low;
   for(int i = 3; i <= InpLookback + 1; i++)
   {
      hh = MathMax(hh, r[i].high);
      ll = MathMin(ll, r[i].low);
   }
   if(c > hh)
      return(-1);
   if(c < ll)
      return(1);
   return(0);
}

// Butun acik islemler bu yonde mi
bool SameDirection(int dir)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!IsMyPosition(ticket))
         continue;
      bool buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if((buy && dir < 0) || (!buy && dir > 0))
         return(false);
   }
   return(true);
}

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

void OpenBatch(int dir)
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
   if(InpTakeProfit < MinStopDistance() * 1.2 || InpStopLoss < MinStopDistance() * 1.2)
   {
      ShowStatus("Kar/zarar mesafesi bu hesap icin cok kucuk, islem acilmadi");
      return;
   }

   double entry = (dir > 0) ? ask : bid;
   double tp    = NormPrice(entry + dir * InpTakeProfit);
   double sl    = NormPrice(entry - dir * InpStopLoss);
   int    opened = 0;

   for(int k = 0; k < InpBatch; k++)
   {
      bool sent = (dir > 0) ? trade.Buy(InpLot, _Symbol, 0, sl, tp, "ScalperBot")
                            : trade.Sell(InpLot, _Symbol, 0, sl, tp, "ScalperBot");
      uint code = trade.ResultRetcode();
      if(!sent || (code != TRADE_RETCODE_DONE && code != TRADE_RETCODE_PLACED))
      {
         Print("ScalperBot islem hatasi: ", trade.ResultRetcodeDescription());
         break;
      }
      opened++;
   }

   statsDirty = true;
   if(opened > 0)
      ShowStatus(((dir > 0) ? "AL acildi: " : "SAT acildi: ") + IntegerToString(opened) + " islem");
   else
      ShowStatus("Islem acilamadi: " + trade.ResultRetcodeDescription());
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
   dayWins   = 0;
   dayLosses = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol ||
         (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != InpMagic)
         continue;
      double profit = HistoryDealGetDouble(deal, DEAL_PROFIT) +
                      HistoryDealGetDouble(deal, DEAL_SWAP) +
                      HistoryDealGetDouble(deal, DEAL_COMMISSION);
      dayClosed += profit;
      if(HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN)
         dayTrades++;
      else if(profit > 0)
         dayWins++;
      else if(profit < 0)
         dayLosses++;
   }
   statsDirty = false;
}

// Bilgisayar saati ile MT5 saati arasindaki fark (dakika)
int LocalOffsetMin()
{
   double diff = (double)(TimeLocal() - TimeTradeServer());
   return((int)MathRound(diff / 1800.0) * 30);
}

// Saati "04:00" gibi yazar. dakika: gunun dakikasi
string HourText(int minutes)
{
   minutes = ((minutes % 1440) + 1440) % 1440;
   return(IntegerToString(minutes / 60, 2, '0') + ":" + IntegerToString(minutes % 60, 2, '0'));
}

// Grafigin sol ustune botun ne yaptigini yazar
void ShowStatus(string note)
{
   lastNote = note;
   int off = LocalOffsetMin();
   Comment("ScalperBot calisiyor\n",
           "Durum: ", lastNote, "\n",
           "Calisma saati (MT5 saati): ", HourText(InpStartHour * 60), " - ", HourText(InpEndHour * 60),
           "   senin saatinle: ", HourText(InpStartHour * 60 + off), " - ", HourText(InpEndHour * 60 + off), "\n",
           "Acik islem: ", CountPositions(), "\n",
           "Bugun: ", dayTrades, " islem acildi, ", dayWins, " kazandi, ", dayLosses, " kaybetti\n",
           "Bugun kapanan kar/zarar: ", DoubleToString(dayClosed, 2), " ", AccountInfoString(ACCOUNT_CURRENCY));
}
//+------------------------------------------------------------------+
