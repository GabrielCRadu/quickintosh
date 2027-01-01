pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
 id:root
 readonly property var supported:['en','es','pt_BR']
 readonly property string setting:ShellConfig.options.general.language
 function normalize(code){const s=String(code || '').replace('-','_').toLowerCase();if(s==='pt' || s.startsWith('pt_'))return 'pt_BR';if(s==='es' || s.startsWith('es_'))return 'es';if(s==='fr' || s.startsWith('fr_'))return 'en';if(s==='en' || s.startsWith('en_'))return 'en';return ''}
 readonly property string detected:normalize(Qt.locale().name) || 'en'
 readonly property string lang:normalize(setting) || detected
 readonly property string localeName:({en:'en_US',es:'es_ES',pt_BR:'pt_BR'})[lang]
 property var tables:({})
 readonly property var catalog:tables[lang] || tables.en || ({})
 readonly property bool ready:tables[lang]!==undefined
 function tr(text,context){
  if(typeof text!=='string')return text===null || text===undefined ? '':String(text)
  const scoped=context ? context+'::'+text:''
  if(scoped && catalog[scoped]!==undefined)return catalog[scoped]
  if(catalog[text]!==undefined)return catalog[text]
  const english=tables.en || ({})
  return english[text]!==undefined ? english[text]:text
 }
 function date(value,format){return new Date(value).toLocaleString(Qt.locale(localeName),format===undefined ? Locale.LongFormat:format)}
 function number(value,precision){return Number(value).toLocaleString(Qt.locale(localeName),'f',precision===undefined ? 0:precision)}
 function plural(one,many,n,context){return root.tr(Math.abs(n)===1 ? one:many,context)}
 function accept(code,text){try{const parsed=JSON.parse(text);if(!parsed || Array.isArray(parsed) || typeof parsed!=='object')throw new Error('Invalid catalog');const next=Object.assign({},tables);next[code]=parsed;tables=next}catch(error){console.warn('Invalid '+code+' UI catalog')}}
 // English and the chosen language are kept, another one is read when chosen.
 // The read finishes before the next frame, so switching never paints a key or
 // a transient fallback language. The file's text is dropped once parsed.
 function load(code){
  if(tables[code]!==undefined)return
  file.path=Quickshell.shellPath('assets/i18n/'+code+'.json')
  file.waitForJob()
  accept(code,file.text())
  file.path=''
 }
 FileView{id:file;preload:true;blockLoading:true}
 onLangChanged:load(lang)
 Component.onCompleted:{load('en');load(lang)}
}
