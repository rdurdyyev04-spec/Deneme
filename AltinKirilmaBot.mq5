//+------------------------------------------------------------------+
//| AltinKirilmaBot.mq5                                              |
//| Altin icin iki yonlu kirilma botu (Buy Stop + Sell Stop).        |
//| Her islemde stop loss var, zararda lot buyutme yok.              |
//+------------------------------------------------------------------+
#property version "1.10"
#include <Trade/Trade.mqh>

input ulong           InpMagic          = 26122201;  // Bot numarasi (diger bottan farkli olmali)
input bool            InpAllowReal      = false;     // Gercek hesapta calismaya izin ver
input double          InpRiskPercent    = 1.0;       // Islem basina risk (bakiyenin %'si)
input double          InpMaxLot         = 0.50;      // En buyuk lot
input double          InpDailyLossPct   = 3.0;       // Gunluk zarar limiti (%)
input int             InpMaxTradesDay   = 10;        // Gunde en fazla islem
input ENUM_TIMEFRAMES InpTF             = PERIOD_M30;  // Zaman dilimi
input int             InpAtrPeriod      = 14;        // ATR periyodu
input double          InpEntryAtr       = 1.0;       // Emir mesafesi (x ATR)
input double          InpStopAtr        = 2.0;       // Stop loss (x ATR)
input double          InpTrailStartAtr  = 3.0;       // Takip bu karda baslar (x ATR)
input double          InpTrailAtr       = 3.0;       // Takip mesafesi (x ATR)
input double          InpMaxSpreadPct   = 15.0;      // En fazla spread (stop mesafesinin %'si)
input double          InpMinAtrPct      = 0.15;      // Piyasa durgunsa islem yok (ATR, fiyatin %'si)
input int             InpStartHour      = 1;         // Baslangic saati (sunucu saati)
input int             InpEndHour        = 24;        // Bitis saati (sunucu saati)
input int             InpFridayClose    = 21;        // Cuma kapatma saati (sunucu saati)
input bool            InpNewsMode       = false;     // Sadece haber saatinde calis
input int             InpNewsHour       = 15;        // Haber saati (sunucu saati)
input int             InpNewsMinute     = 30;        // Haber dakikasi

CTrade   trade;
int      atrHandle = INVALID_HANDLE;
datetime lastBar   = 0;
datetime statsDay  = 0;
bool     statsDirty = true;
double   dayClosed = 0;    // bugun kapanan kar/zarar
int      dayTrades = 0;    // bugun acilan islem
bool     dayHalted = false;
string   runSymbol = "";   // botun en son calistigi sembol

//+------------------------------------------------------------------+
int OnInit()
{
   if(!InpAllowReal && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
   {
      Alert("Bu bot su an sadece demo hesapta calisir (InpAllowReal = false).");
      return(INIT_FAILED);
   }
   if(InpRiskPercent <= 0 || InpRiskPercent > 5 || InpMaxLot <= 0 || InpDailyLossPct <= 0 ||
      InpAtrPeriod < 1 || InpEntryAtr <= 0 || InpStopAtr <= 0 || InpTrailAtr <= 0 ||
      InpTrailStartAtr <= 0 || InpMaxSpreadPct <= 0 || InpMinAtrPct < 0)
   {
      Alert("Ayarlar hatali. Risk 0-5 arasinda, diger degerler sifirdan buyuk olmali.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Alert("Uyari: hesap hedging degil. Diger bot da ayni sembolde calisirsa islemler karisir.");
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Alert("Uyari: bu bot altin icin yazildi, grafik: ", _Symbol);

   atrHandle = iATR(_Symbol, InpTF, InpAtrPeriod);
   if(atrHandle == INVALID_HANDLE)
      return(INIT_FAILED);

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);

   if(runSymbol != "" && runSymbol != _Symbol)   // grafikte sembol degisti
   {
      DeletePendings(runSymbol);
      lastBar    = 0;
      statsDirty = true;
   }
   runSymbol = _Symbol;
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   // Zaman dilimi degisince emirler yerinde kalsin.
   // Diger durumlarda sahipsiz emir kalmasin.
   if(reason != REASON_CHARTCHANGE)
   {
      DeletePendings();
      lastBar = 0;     // yeniden baslayinca emirler hemen kurulsun
   }
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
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
   double atr = GetAtr();
   if(atr <= 0)
      return;

   UpdateDayStats();
   int positions = CountPositions();

   // 1) Gunluk zarar limiti
   double limit = AccountInfoDouble(ACCOUNT_BALANCE) * InpDailyLossPct / 100.0;
   if(!dayHalted && dayClosed + FloatingProfit() <= -limit)
   {
      dayHalted = true;
      Print("Gunluk zarar limiti doldu, bot yarina kadar durdu.");
   }
   if(dayHalted || IsFridayClose())
   {
      DeletePendings();
      ClosePositions();
      return;
   }

   // 2) Acik islem varsa diger emri sil ve stopu takip ettir
   if(positions > 0)
   {
      DeletePendings();
      TrailPositions(atr);
      return;
   }

   // 3) Islem acmaya uygun degilse bekleyen emir birakma
   if(!InTradingWindow() || dayTrades >= InpMaxTradesDay || !SpreadOk(atr) || !MarketActive(atr))
   {
      DeletePendings();
      return;
   }

   // 4) Her yeni mumda emirleri guncel fiyatin etrafina koy
   datetime bar = iTime(_Symbol, InpTF, 0);
   if(bar == 0 || bar == lastBar)
      return;
   lastBar = bar;
   if(InpNewsMode && CountPendings() > 0)
      return;          // haber aninda emirleri yerinden oynatma
   if(DeletePendings())
      PlacePair(atr);
}

//+------------------------------------------------------------------+
double GetAtr()
{
   double buf[1];
   if(CopyBuffer(atrHandle, 0, 1, 1, buf) != 1)   // kapanmis son mum
      return(0);
   return(buf[0]);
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

bool SpreadOk(double atr)
{
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return(spread <= atr * InpStopAtr * InpMaxSpreadPct / 100.0);
}

bool MarketActive(double atr)
{
   return(atr >= SymbolInfoDouble(_Symbol, SYMBOL_BID) * InpMinAtrPct / 100.0);
}

bool InTradingWindow()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(InpNewsMode)
   {
      int now  = t.hour * 60 + t.min;
      int news = InpNewsHour * 60 + InpNewsMinute;
      return(now >= news - 5 && now < news + 10);
   }
   return(t.hour >= InpStartHour && t.hour < InpEndHour);
}

bool IsFridayClose()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return(t.day_of_week == 5 && t.hour >= InpFridayClose);
}

//+------------------------------------------------------------------+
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

void PlacePair(double atr)
{
   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minD = MinStopDistance();
   double dist = MathMax(atr * InpEntryAtr, minD * 1.2);
   double stop = MathMax(atr * InpStopAtr,  minD * 1.2);

   double buyPrice  = NormPrice(ask + dist);
   double buySl     = NormPrice(buyPrice - stop);
   double sellPrice = NormPrice(bid - dist);
   double sellSl    = NormPrice(sellPrice + stop);

   double buyLot  = CalcLot(ORDER_TYPE_BUY,  buyPrice,  buySl);
   double sellLot = CalcLot(ORDER_TYPE_SELL, sellPrice, sellSl);
   if(buyLot <= 0 || sellLot <= 0)
      return;

   if(!trade.BuyStop(buyLot, buyPrice, _Symbol, buySl, 0, ORDER_TIME_GTC, 0, "AltinKirilma"))
      Print("Buy Stop hatasi: ", trade.ResultRetcodeDescription());
   if(!trade.SellStop(sellLot, sellPrice, _Symbol, sellSl, 0, ORDER_TIME_GTC, 0, "AltinKirilma"))
      Print("Sell Stop hatasi: ", trade.ResultRetcodeDescription());
}

//+------------------------------------------------------------------+
bool IsMyOrder(ulong ticket, string symbol)
{
   return(ticket > 0 && OrderGetString(ORDER_SYMBOL) == symbol &&
          (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic);
}

bool IsMyPosition(ulong ticket)
{
   return(ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic);
}

int CountPendings()
{
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
      if(IsMyOrder(OrderGetTicket(i), _Symbol))
         n++;
   return(n);
}

int CountPositions()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(IsMyPosition(PositionGetTicket(i)))
         n++;
   return(n);
}

double FloatingProfit()
{
   double sum = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(IsMyPosition(PositionGetTicket(i)))
         sum += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   return(sum);
}

bool DeletePendings(string symbol = "")
{
   if(symbol == "")
      symbol = _Symbol;
   bool ok = true;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(IsMyOrder(ticket, symbol) && !trade.OrderDelete(ticket))
         ok = false;
   }
   return(ok);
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

void TrailPositions(double atr)
{
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double trail = MathMax(atr * InpTrailAtr, MinStopDistance() * 1.2);
   double start = atr * InpTrailStartAtr;
   double step  = atr * 0.1;   // stopu her tikte degil, anlamli harekette tasi

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!IsMyPosition(ticket))
         continue;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         double newSl = NormPrice(bid - trail);
         if(bid - open >= start && newSl > sl + step)
            trade.PositionModify(ticket, newSl, 0);
      }
      else
      {
         double newSl = NormPrice(ask + trail);
         if(open - ask >= start && (sl == 0 || newSl < sl - step))
            trade.PositionModify(ticket, newSl, 0);
      }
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
      dayHalted  = false;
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
//+------------------------------------------------------------------+
