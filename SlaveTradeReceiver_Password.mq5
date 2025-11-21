//+------------------------------------------------------------------+
//| Slave Trade Receiver - Copy Trades (With Password)               |
//| حساب المستقبل - يستقبل وينسخ الصفقات مع كلمة مرور              |
//+------------------------------------------------------------------+
#property strict
#property copyright "Free use"
#property version   "1.10"

#include <Trade/Trade.mqh>

input string  SignalFileName = "CopySignals.csv"; // نفس اسم ملف القائد (ملف مشترك)
input double  LotMultiplier  = 1.0;              // مضاعف اللوت (1 = نفس حجم القائد)
input ulong   SlaveMagic     = 654321;           // ماجيك نمبر صفقات الناسخ
input string  CopyPassword   = "1986";           // كلمة المرور لتفعيل النسخ

CTrade trade;

// آخر إشارة تمت معالجتها
static int lastProcessedSignalId = 0;

//--------------------------------------------------------------------
// فتح صفقة على حساب الناسخ
//--------------------------------------------------------------------
bool OpenSlavePosition(string symbol,
                       int    type,
                       double master_volume,
                       double sl,
                       double tp)
{
   double volume = NormalizeDouble(master_volume * LotMultiplier, 2);

   if(volume <= 0.0)
   {
      Print("Slave: Volume <= 0, cancel open.");
      return(false);
   }

   trade.SetExpertMagicNumber(SlaveMagic);

   bool result = false;

   if(type == POSITION_TYPE_BUY)
      result = trade.Buy(volume, symbol, 0.0, sl, tp);
   else if(type == POSITION_TYPE_SELL)
      result = trade.Sell(volume, symbol, 0.0, sl, tp);
   else
   {
      Print("Slave: Unknown position type: ", type);
      return(false);
   }

   if(!result)
   {
      Print("Slave: Failed to open trade. Error=", GetLastError());
      return(false);
   }

   Print("Slave: Opened trade => symbol=", symbol,
         " type=", type,
         " vol=", volume);
   return(true);
}

//--------------------------------------------------------------------
// إغلاق كل صفقات هذا الإكسبرت على هذا الزوج فقط
//--------------------------------------------------------------------
void CloseSlavePositions(string symbol)
{
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong pos_ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(pos_ticket))
         continue;

      string pos_symbol = PositionGetString(POSITION_SYMBOL);
      ulong  pos_magic  = (ulong)PositionGetInteger(POSITION_MAGIC);

      if(pos_symbol == symbol && pos_magic == SlaveMagic)
      {
         double volume = PositionGetDouble(POSITION_VOLUME);
         ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

         trade.SetExpertMagicNumber(SlaveMagic);

         bool closed = false;
         if(type == POSITION_TYPE_BUY)
            closed = trade.Sell(volume, symbol);
         else if(type == POSITION_TYPE_SELL)
            closed = trade.Buy(volume, symbol);

         if(closed)
            Print("Slave: Closed position. ticket=", pos_ticket);
         else
            Print("Slave: Failed to close ticket=", pos_ticket,
                  " error=", GetLastError());
      }
   }
}

//--------------------------------------------------------------------
// قراءة الملف ومعالجة آخر إشارة جديدة
//--------------------------------------------------------------------
void CheckSignals()
{
   int handle = FileOpen(SignalFileName,
                         FILE_READ | FILE_CSV | FILE_COMMON,
                         ';');
   if(handle == INVALID_HANDLE)
   {
      // أول مرة ممكن الملف غير موجود – عادي
      return;
   }

   // نقرأ كامل الملف ونحتفظ بآخر سطر فقط
   string last_action   = "";
   int    last_signalId = 0;
   long   last_ticket   = 0;
   string last_symbol   = "";
   int    last_type     = -1;
   double last_volume   = 0.0;
   double last_sl       = 0.0;
   double last_tp       = 0.0;

   while(!FileIsEnding(handle))
   {
      string action = FileReadString(handle);
      if(FileIsEnding(handle))
         break;

      int    signalId = (int)FileReadInteger(handle);
      long   ticket   = FileReadInteger(handle);
      string symbol   = FileReadString(handle);
      int    type     = (int)FileReadInteger(handle);
      double volume   = FileReadNumber(handle);
      double sl       = FileReadNumber(handle);
      double tp       = FileReadNumber(handle);

      // نخزن آخر سطر
      last_action   = action;
      last_signalId = signalId;
      last_ticket   = ticket;
      last_symbol   = symbol;
      last_type     = type;
      last_volume   = volume;
      last_sl       = sl;
      last_tp       = tp;
   }

   FileClose(handle);

   // لا توجد إشارة جديدة
   if(last_signalId == 0 || last_signalId <= lastProcessedSignalId)
      return;

   Print("Slave: New signal => action=", last_action,
         " id=", last_signalId,
         " symbol=", last_symbol);

   if(last_action == "OPEN")
   {
      OpenSlavePosition(last_symbol, last_type, last_volume, last_sl, last_tp);
   }
   else if(last_action == "CLOSE")
   {
      CloseSlavePositions(last_symbol);
   }

   lastProcessedSignalId = last_signalId;
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   // تحقق من كلمة المرور
   if(CopyPassword != "1986")
   {
      Print("Slave: Wrong password. Contact support.");
      return(INIT_FAILED);
   }

   Print("Slave: Trade Receiver initialized. Magic=", SlaveMagic);
   lastProcessedSignalId = 0;
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("Slave: Trade Receiver deinitialized. reason=", reason);
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   CheckSignals();
}
//+------------------------------------------------------------------+
