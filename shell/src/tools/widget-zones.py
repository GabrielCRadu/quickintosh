"""Validated IANA clock locations; no shell evaluation of widget input."""
from datetime import datetime,timezone
from zoneinfo import ZoneInfo,ZoneInfoNotFoundError
import json,sys
import zoneinfo
from pathlib import Path
DATABASE="@@tzdata@@/share/zoneinfo"
if Path(DATABASE).is_dir():zoneinfo.reset_tzpath([DATABASE,*zoneinfo.TZPATH])

def clocks(entries,twelve=False):
 result={}
 for entry in entries[:8]:
  zone=str(entry.get('tz',''))
  try:
   now=datetime.now(ZoneInfo(zone))
   delta=(now.utcoffset()-now.astimezone().utcoffset()).total_seconds()/3600
   result[zone]={'hour':now.hour,'minute':now.minute,'offset':f'{delta:+g} h','time':now.strftime('%I:%M %p' if twelve else '%H:%M').lstrip('0') if twelve else now.strftime('%H:%M'),'day':now.strftime('%a'),'valid':True}
  except (ZoneInfoNotFoundError,ValueError):result[zone]={'time':'—','day':'Invalid time zone','valid':False}
 return result
def offsets(zones,milliseconds):
 moment=datetime.fromtimestamp(milliseconds/1000,timezone.utc)
 result={}
 for zone in map(str,zones[:8]):
  try:result[zone]={'utcOffsetMin':moment.astimezone(ZoneInfo(zone)).utcoffset().total_seconds()/60,'valid':True}
  except (ZoneInfoNotFoundError,ValueError,OSError):result[zone]={'utcOffsetMin':0,'valid':False}
 return result
if __name__=='__main__':
 try:
  if sys.argv[1]=='--offsets':print(json.dumps(offsets(json.loads(sys.argv[2]),float(sys.argv[3]))))
  else:print(json.dumps(clocks(json.loads(sys.argv[1]),len(sys.argv)>2 and sys.argv[2]=='true')))
 except (ValueError,IndexError,TypeError):print('{}')
