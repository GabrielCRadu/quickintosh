import qs.startup as Startup
import qs.services as RenderPolicy
import qs.ui.settings.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.components
import qs.components.glass
Scope {
 id:root
 readonly property var entry:WidgetState.entryOf(WidgetState.editingZone,WidgetState.editingId)
 Loader{
  active:WidgetState.editingId!=='' && root.entry!==null
  sourceComponent:PanelWindow{
    Binding on visible { when: Startup.Gate.pending; value: false }

   property bool nativeDialogVisible:picker.visible || folderPicker.visible
   property string assetRole:'media'
   function localPath(url){return decodeURIComponent(String(url).replace(/^file:\/\//,''))}
   function chooseAsset(role){
    win.assetRole=role
    picker.fileMode=role==='media' ? FileDialog.OpenFiles:FileDialog.OpenFile
    picker.title=role==='audio' ? I18n.tr('Choose music'):role==='cover' ? I18n.tr('Choose cover'):role==='lyrics' ? I18n.tr('Choose LRC'):I18n.tr('Choose media')
    picker.nameFilters=role==='audio' ? [I18n.tr('Audio')+' (*.mp3 *.flac *.ogg *.wav *.m4a *.aac *.opus)']:role==='lyrics' ? [I18n.tr('Lyrics')+' (*.lrc)']:role==='cover' ? [I18n.tr('Images')+' (*.png *.jpg *.jpeg *.webp *.avif *.gif)']:[I18n.tr('Media')+' (*.png *.jpg *.jpeg *.webp *.avif *.gif *.bmp *.tif *.tiff *.mp4 *.mkv *.webm *.mov *.m4v *.avi *.ogv)']
    picker.open()
   }
   function acceptAssets(urls){
    if(!root.entry || !urls.length)return
    const files=urls.map(win.localPath),path=files[0]
    if(win.assetRole==='media'){const previous=root.entry.mediaFolder ? []:root.entry.mediaFiles || (root.entry.image ? [root.entry.image]:[]);const merged=Array.from(new Set(previous.concat(files)));WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{mediaFiles:merged,image:merged[0] || '',mediaFolder:''})}
    else if(win.assetRole==='audio'){
     WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{audioFile:path})
     if(audioMetadata.running)audioMetadata.running=false
     audioMetadata.path=path;Qt.callLater(function(){audioMetadata.running=true})
    }
    else if(win.assetRole==='cover')WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{musicCover:path})
    else if(win.assetRole==='lyrics')WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lyricsFile:path})
   }
   function acceptFolder(url){if(root.entry && String(url))WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{mediaFolder:win.localPath(url),mediaFiles:[],image:''})}
   id:win;visible:true;color:'transparent'
   anchors{left:true;right:true;top:true;bottom:true}
   exclusionMode:ExclusionMode.Ignore
   WlrLayershell.layer:win.nativeDialogVisible ? WlrLayer.Bottom:WlrLayer.Overlay
   WlrLayershell.namespace:'quickintosh:widget-editor'
   WlrLayershell.keyboardFocus:win.nativeDialogVisible ? WlrKeyboardFocus.None:WlrKeyboardFocus.Exclusive
   mask:Region{item:win.nativeDialogVisible ? null:win.contentItem}
   property real editorOffsetX:0
   property real editorOffsetY:0
   property string editorPage:'appearance'
   readonly property var editorTabs:{const tabs=[{key:'appearance',label:I18n.tr('Appearance')}];if(['image','musicsticker','textsticker','lyricssticker','clock','worldclock','calendar','tasks','timer','quote','weather'].includes(root.entry.type))tabs.push({key:'content',label:I18n.tr('Content')});if(['personalclock','textsticker','lyricssticker'].includes(root.entry.type))tabs.push({key:'typography',label:I18n.tr('Typography')});if(root.entry.type==='personalclock')tabs.push({key:'date',label:I18n.tr('Time & Date')});return tabs}
   property bool closing:false
   function finish(){if(closing)return;closing=true;closeDelay.restart()}
   Timer{id:closeDelay;interval:160;onTriggered:{WidgetState.editingId=''}}
   GlassBackdrop{element:'widget-editor';gateEnabled:false;excludedPid:Quickshell.processId}



   Item{
    id:card;x:Math.max(12,Math.min(win.width-width-12,(win.width-width)/2+win.editorOffsetX));y:Math.max(12,Math.min(win.height-height-12,(win.height-height)/2+win.editorOffsetY));width:Math.min(720,win.width-48)
    height:Math.min(780,win.height-64)
    GalleryMaterial{anchors.fill:parent;radius:18}
    opacity:win.closing ? 0:1;scale:win.closing ? .96:1
    Behavior on opacity{NumberAnimation{duration:RenderPolicy.ShellMotion.duration(150)}}
    Behavior on scale{NumberAnimation{duration:RenderPolicy.ShellMotion.duration(150);easing.type:Easing.OutCubic}}
    
    MouseArea{anchors.fill:parent}
    ColumnLayout{
     id:editorHeader;anchors{left:parent.left;right:parent.right;top:parent.top;margins:24}
spacing:18
     Item{Layout.fillWidth:true;implicitHeight:52
      MouseArea{
       anchors.fill:parent;z:2;cursorShape:pressed ? Qt.ClosedHandCursor:Qt.OpenHandCursor
       property point start:Qt.point(0,0);property point offset:Qt.point(0,0)
       onPressed:mouse=>{start=mapToItem(win.contentItem,mouse.x,mouse.y);offset=Qt.point(win.editorOffsetX,win.editorOffsetY)}
       onPositionChanged:mouse=>{if(!pressed)return;const point=mapToItem(win.contentItem,mouse.x,mouse.y),dx=(win.width-card.width)/2,dy=(win.height-card.height)/2;win.editorOffsetX=Math.max(12-dx,Math.min(dx-12,offset.x+point.x-start.x));win.editorOffsetY=Math.max(12-dy,Math.min(dy-12,offset.y+point.y-start.y))}
       onDoubleClicked:{win.editorOffsetX=0;win.editorOffsetY=0}
      }

      Text{anchors{left:parent.left;top:parent.top}
text:I18n.tr(WidgetRegistry.info(root.entry.type)?.title || 'Widget');font.family:'SF Pro Display';font.pixelSize:24;color:Theme.textPrimary;font.weight:Font.Bold}
      Text{anchors{left:parent.left;bottom:parent.bottom}
text:I18n.tr('Customize Widget');font.pixelSize:12;color:Theme.textSecondary}
      
     }
     Rectangle{Layout.fillWidth:true;height:38;radius:11;color:'transparent'
      GalleryMaterial{anchors.fill:parent;radius:11;tintAlpha:0.055}
      RowLayout{anchors.fill:parent;anchors.margins:3;spacing:3
       Repeater{model:win.editorTabs
        delegate:Rectangle{required property var modelData;Layout.fillWidth:true;Layout.fillHeight:true;radius:8;antialiasing:true;border.width:1;border.color:win.editorPage===modelData.key ? Qt.alpha(Theme.accent,.48):'transparent';color:win.editorPage===modelData.key ? (Qt.alpha(Theme.accent, Theme.isLight ? .22 : .32)):'transparent'
         Text{anchors.centerIn:parent;text:I18n.tr(parent.modelData.label);color:Theme.textPrimary;font.pixelSize:12;font.weight:win.editorPage===parent.modelData.key ? Font.DemiBold:Font.Normal}
         MouseArea{anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:{win.editorPage=parent.modelData.key;editorScroll.contentItem.contentY=0}}
        }
       }
      }
     }
    }
    ScrollView{
     id:editorScroll;anchors{left:parent.left;right:parent.right;top:editorHeader.bottom;bottom:parent.bottom;leftMargin:24;rightMargin:24;topMargin:22;bottomMargin:88}
clip:true
     contentWidth:availableWidth;ScrollBar.horizontal.policy:ScrollBar.AlwaysOff
     ColumnLayout{id:column;width:editorScroll.availableWidth;spacing:18
EditorGroup{title:I18n.tr('Widget appearance');visible:win.editorPage==='appearance'
RowLayout{visible:root.entry.type==='weather';Layout.fillWidth:true;Layout.minimumHeight:40;Text{text:I18n.tr('Weather background');color:Theme.textPrimary;Layout.fillWidth:true}TahoeCombo{model:[I18n.tr('Liquid Glass'),I18n.tr('Atmospheric')];currentIndex:root.entry.weatherBackground==='atmosphere'?1:0;onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{weatherBackground:i===1?'atmosphere':'glass'})}}
WidgetFontPicker{visible:!['personalclock','musicsticker','textsticker','lyricssticker','image'].includes(root.entry.type);entry:root.entry}
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
      Text{text:I18n.tr('Size');color:Theme.textPrimary;Layout.fillWidth:true}
      TahoeCombo{model:WidgetRegistry.sizesOf(root.entry.type,root.entry.variant || '');textRole:'';currentIndex:Math.max(0,model.indexOf(root.entry.size));displayText:WidgetRegistry.sizeLabels[currentText] || currentText;onActivated:i=>WidgetState.resizeWidget(WidgetState.editingZone,WidgetState.editingId,model[i])}
     }
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
      Text{text:I18n.tr('Appearance');color:Theme.textPrimary;Layout.fillWidth:true}
      TahoeCombo{model:['Follow Settings','Full Color','Liquid Glass','Light','Dark','Tinted','Transparent'];currentIndex:Math.max(0,['auto','color','clear','light','dark','tinted','transparent'].indexOf(root.entry.theme || 'auto'));onActivated:i=>WidgetState.setTheme(WidgetState.editingZone,WidgetState.editingId,['auto','color','clear','light','dark','tinted','transparent'][i])}
     }
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
      Text{text:I18n.tr('Surface');color:Theme.textPrimary;Layout.fillWidth:true}
      TahoeCombo{model:['Follow Settings','Liquid Glass','Solid','Transparent'];currentIndex:Math.max(0,['auto','glass','solid','transparent'].indexOf(root.entry.material || 'auto'));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{material:i===0 ? '':['auto','glass','solid','transparent'][i]})}
     }
}
EditorGroup{title:I18n.tr('Liquid Glass');visible:root.entry.type.startsWith('lg_') && win.editorPage==='appearance'
 ConfigSlider{text:I18n.tr('Corner radius');from:0;to:160;decimals:0;valueSuffix:' px';value:root.entry.lgCornerRadius ?? 100;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgCornerRadius:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Roundness');from:2;to:12;decimals:1;value:root.entry.lgRoundness ?? 7.5;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgRoundness:Math.round(v*10)/10})}
 ConfigSlider{text:I18n.tr('Refraction thickness');from:0;to:80;decimals:0;valueSuffix:' px';value:root.entry.lgRefractThickness ?? 50;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgRefractThickness:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Index of refraction');from:1;to:2.5;decimals:2;value:root.entry.lgRefractIOR ?? 1.70;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgRefractIOR:Math.round(v*100)/100})}
 ConfigSlider{text:I18n.tr('Refraction scale');from:0;to:150;decimals:0;value:root.entry.lgRefractScale ?? 90;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgRefractScale:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Tint opacity');from:0;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgTintAlpha ?? 5;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgTintAlpha:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Chromatic fringe');from:0;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgChromaStrength ?? 30;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgChromaStrength:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Specular strength');from:0;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgSpecStrength ?? 85;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgSpecStrength:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Blur radius');from:0;to:64;decimals:0;valueSuffix:' px';value:root.entry.lgBlurRadius ?? 2;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgBlurRadius:Math.round(v)})}
 RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
  Text{text:I18n.tr('Blur algorithm');color:Theme.textPrimary;Layout.fillWidth:true}
  TahoeCombo{model:[I18n.tr('Dual Kawase'),I18n.tr('Gaussian')];currentIndex:(root.entry.lgBlurAlgorithm ?? 0)===1 ? 1:0;onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgBlurAlgorithm:i})}
 }
 ConfigSwitch{text:I18n.tr('Realtime refraction');checked:!!root.entry.lgRealtimeRefraction;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgRealtimeRefraction:v})}
 ConfigSwitch{visible:['lg_clock_analog','lg_clock_analog_2','lg_city_1','lg_city_2','lg_city_3'].includes(root.entry.type);text:I18n.tr('Opaque solid background');checked:root.entry.lgOpaqueBackground!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgOpaqueBackground:v})}
}
EditorGroup{title:I18n.tr('Glass text clock');visible:root.entry.type==='lg_clock_glass_text' && win.editorPage==='appearance'
 RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
  Text{text:I18n.tr('Digit font');color:Theme.textPrimary;Layout.fillWidth:true}
  TahoeCombo{model:['Rubik (Soft)','Baloo 2 (Rounded)','Poiret One (Rails)','DM Serif Display','Bungee (Display)'];currentIndex:Math.max(0,Math.min(4,root.entry.lgGlyphFont ?? 0));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgGlyphFont:i})}
 }
 ConfigSlider{text:I18n.tr('Text tint opacity');from:0;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgTextTintPct ?? 20;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgTextTintPct:Math.round(v)})}
 ColorSetting{label:I18n.tr('Text tint color');value:root.entry.lgTextColor || '#ffffff';onPicked:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgTextColor:String(v)})}
}
EditorGroup{title:I18n.tr('Calendar options');visible:root.entry.type==='lg_calendar' && win.editorPage==='appearance'
 RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
  Text{text:I18n.tr('First day of week');color:Theme.textPrimary;Layout.fillWidth:true}
  TahoeCombo{model:[I18n.tr('Sunday'),I18n.tr('Monday')];currentIndex:(root.entry.lgFirstDayOfWeek ?? 0)===1 ? 1:0;onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgFirstDayOfWeek:i})}
 }
 RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
  Text{text:I18n.tr('Event lookahead');color:Theme.textPrimary;Layout.fillWidth:true}
  TahoeCombo{model:['7 days','14 days','30 days','60 days'];currentIndex:Math.max(0,Math.min(3,root.entry.lgEventLookaheadDays ?? 2));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgEventLookaheadDays:i})}
 }
 ConfigSwitch{text:I18n.tr('Auto font size');checked:root.entry.lgAutoFontSize!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgAutoFontSize:v})}
 ConfigSlider{visible:root.entry.lgAutoFontSize===false;text:I18n.tr('Calendar font size');from:9;to:24;decimals:0;valueSuffix:' px';value:root.entry.lgGridFontSize ?? 13;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgGridFontSize:Math.round(v)})}
 ConfigSlider{visible:root.entry.lgAutoFontSize===false;text:I18n.tr('Event font size');from:9;to:22;decimals:0;valueSuffix:' px';value:root.entry.lgEventFontSize ?? 12;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgEventFontSize:Math.round(v)})}
}
EditorGroup{title:I18n.tr('Weather options');visible:root.entry.type==='lg_weather' && win.editorPage==='appearance'
 ConfigSwitch{text:I18n.tr('Use Fahrenheit');checked:!!root.entry.weatherFahrenheit;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{weatherFahrenheit:v})}
 ConfigSwitch{text:I18n.tr('Show location name');checked:root.entry.weatherLocation!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{weatherLocation:v})}
}
EditorGroup{title:I18n.tr('World clock cities');visible:['lg_city_1','lg_city_2','lg_city_3'].includes(root.entry.type) && win.editorPage==='appearance'
 Text{Layout.fillWidth:true;text:I18n.tr('One per line: Name | IANA timezone');color:Theme.textSecondary;font.pixelSize:11}
 TextArea{Layout.fillWidth:true;wrapMode:TextEdit.Wrap;selectByMouse:true;color:Theme.textPrimary;text:(root.entry.worldCities || [{name:'Cupertino',tz:'America/Los_Angeles'},{name:'Tokyo',tz:'Asia/Tokyo'},{name:'Sydney',tz:'Australia/Sydney'},{name:'Paris',tz:'Europe/Paris'}]).map(c=>c.name+' | '+c.tz).join('\n');onActiveFocusChanged:if(!activeFocus){const cities=text.split('\n').map(line=>{const parts=line.split('|');return {name:(parts[0] || '').trim(),tz:(parts[1] || '').trim()}}).filter(c=>c.name && c.tz).slice(0,4);if(cities.length)WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{worldCities:cities})}}
}
EditorGroup{title:I18n.tr('Music lyrics options');visible:root.entry.type==='lg_music' && win.editorPage==='appearance'
 ConfigSwitch{text:I18n.tr('Blur distant lyrics');checked:root.entry.lgLyricsBlur!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgLyricsBlur:v})}
 ConfigSwitch{text:I18n.tr('Show track title in lyrics');checked:root.entry.lgLyricsShowTitle!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgLyricsShowTitle:v})}
 ConfigSlider{text:I18n.tr('Active lyric opacity');from:20;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgLyricsActiveOpacity ?? 100;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgLyricsActiveOpacity:Math.round(v)})}
 ConfigSlider{text:I18n.tr('Inactive lyric opacity');from:10;to:100;decimals:0;valueSuffix:'%';value:root.entry.lgLyricsInactiveOpacity ?? 40;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgLyricsInactiveOpacity:Math.round(v)})}
}
EditorGroup{title:I18n.tr('Photos options');visible:root.entry.type==='lg_photos' && win.editorPage==='appearance'
 RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
  Text{text:root.entry.lgPhotosFolder || root.entry.mediaFolder || I18n.tr('Pictures folder');color:Theme.textSecondary;Layout.fillWidth:true;elide:Text.ElideMiddle}
  TahoeButton{text:I18n.tr('Choose folder…');onClicked:folderPicker.open()}
 }
 ConfigSlider{text:I18n.tr('Slide interval');from:1;to:60;decimals:0;valueSuffix:' min';value:root.entry.lgPhotosIntervalMin ?? 5;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgPhotosIntervalMin:Math.round(v)})}
 ConfigSwitch{text:I18n.tr('Shuffle photos');checked:!!root.entry.lgPhotosShuffle;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{lgPhotosShuffle:v})}
}
EditorGroup{title:I18n.tr('Clock layout');visible:root.entry.type==='personalclock' && win.editorPage==='appearance'
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
       Text{text:I18n.tr('Design');color:Theme.textPrimary;Layout.fillWidth:true}
       TahoeCombo{model:['Classic','Stacked','Minimal'];currentIndex:Math.max(0,['classic','stacked','minimal'].indexOf(root.entry.variant || 'classic'));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{variant:['classic','stacked','minimal'][i]})}
      }
}
EditorGroup{title:I18n.tr('Colors & effects');visible:root.entry.type==='personalclock' && win.editorPage==='appearance'
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
       Text{text:I18n.tr('Text effect');color:Theme.textPrimary;Layout.fillWidth:true}
       TahoeCombo{model:['Solid','Liquid Glass','Gradient','Shadow'];currentIndex:Math.max(0,['solid','glass','gradient','shadow'].indexOf(root.entry.clockEffect || 'solid'));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockEffect:['solid','glass','gradient','shadow'][i]})}
      }
RowLayout{Layout.fillWidth:true
 Text{text:I18n.tr('Color composition');color:Theme.textPrimary;Layout.fillWidth:true}
 TahoeCombo{model:['Single color','Left & right','Top & bottom','Diagonal','Stripes','Three colors'];currentIndex:Math.max(0,['single','horizontal','vertical','diagonal','stripes','trio'].indexOf(root.entry.clockColorLayout || 'single'));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockColorLayout:['single','horizontal','vertical','diagonal','stripes','trio'][i]})}
}
ConfigSwitch{visible:(root.entry.clockColorLayout || 'single')!=='single';text:I18n.tr('Use wallpaper palette');checked:root.entry.clockPartPalette!==false;onToggled:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartPalette:v})}
ColorSetting{visible:(root.entry.clockColorLayout || 'single')!=='single' && root.entry.clockPartPalette===false;label:I18n.tr('First color');value:root.entry.clockPartFirst || '#ffb6ce';onPicked:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartFirst:String(v)})}
ColorSetting{visible:(root.entry.clockColorLayout || 'single')!=='single' && root.entry.clockPartPalette===false;label:I18n.tr('Second color');value:root.entry.clockPartSecond || '#89cfff';onPicked:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartSecond:String(v)})}
ColorSetting{visible:root.entry.clockColorLayout==='trio' && root.entry.clockPartPalette===false;label:I18n.tr('Third color');value:root.entry.clockPartThird || '#e6caff';onPicked:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartThird:String(v)})}
ConfigSlider{visible:['horizontal','vertical','diagonal','stripes'].includes(root.entry.clockColorLayout || 'single');text:I18n.tr('Color division');from:.05;to:.95;decimals:2;value:root.entry.clockPartSplit ?? .5;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartSplit:v})}
ConfigSlider{visible:(root.entry.clockColorLayout || 'single')!=='single';text:I18n.tr('Color blending');from:0;to:.5;decimals:2;value:root.entry.clockPartSoftness ?? 0;onMoved:v=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockPartSoftness:v})}

ConfigSwitch{text:I18n.tr('Animate changing digits');checked:!!root.entry.clockAnimate;onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockAnimate:value})}
ConfigSwitch{text:I18n.tr('Use accent color');checked:root.entry.clockColorMode==='accent';onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockColorMode:value ? 'accent':'custom'})}
ColorSetting{visible:root.entry.clockColorMode!=='accent';label:I18n.tr('Clock color');value:root.entry.clockColor || Theme.textPrimary;onPicked:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockColor:String(value)})}
ColorSetting{visible:root.entry.clockEffect==='gradient';label:I18n.tr('Gradient color');value:root.entry.clockGradientColor || Theme.accent;onPicked:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockGradientColor:String(value)})}
ConfigSlider{visible:root.entry.clockEffect==='glass';text:I18n.tr('Glass highlight');from:0;to:1;decimals:2;value:root.entry.clockGlassHighlight ?? .55;onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockGlassHighlight:value})}
}
EditorGroup{title:I18n.tr('Clock typography');visible:root.entry.type==='personalclock' && win.editorPage==='typography'
TahoeCombo{Layout.fillWidth:true;model:LockClockStyle.styles.map(style=>style.name);currentIndex:root.entry.clockStyle ?? (root.entry.variant==='minimal' ? 3:root.entry.variant==='stacked' ? 1:0);onActivated:index=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockStyle:index,clockFont:''})}
TahoeField{Layout.fillWidth:true;text:root.entry.clockFont || '';placeholderText:I18n.tr('Custom font family');onEditingFinished:WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockFont:text.trim()})}
ConfigSwitch{text:I18n.tr('Scale text with widget');checked:root.entry.clockAutoSize ?? (root.entry.clockSize===undefined);onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockAutoSize:value})}
ConfigSlider{visible:!(root.entry.clockAutoSize ?? (root.entry.clockSize===undefined));text:I18n.tr('Font size');from:20;to:500;decimals:0;value:root.entry.clockSize || 76;onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockSize:Math.round(value),clockAutoSize:false})}
ConfigSlider{text:I18n.tr('Weight');from:0;to:100;decimals:0;valueSuffix:'%';value:100*(root.entry.clockWeight ?? (root.entry.variant==='minimal' ? .25:root.entry.variant==='stacked' ? .4:.6));onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockWeight:value/100})}
ConfigSlider{text:I18n.tr('Letter spacing');from:-4;to:20;decimals:1;value:root.entry.clockSpacing ?? LockClockStyle.styleAt(root.entry.clockStyle || 0).spacing;onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockSpacing:value})}
ConfigSwitch{text:I18n.tr('Italic');checked:root.entry.clockItalic ?? LockClockStyle.styleAt(root.entry.clockStyle || 0).italic;onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockItalic:value})}
RowLayout{Layout.fillWidth:true;Layout.minimumHeight:40
       Text{text:I18n.tr('Text alignment');color:Theme.textPrimary;Layout.fillWidth:true}
       TahoeCombo{model:['Left','Center','Right'];currentIndex:Math.max(0,['left','center','right'].indexOf(root.entry.clockAlign || 'center'));onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockAlign:['left','center','right'][i]})}
      }
}
EditorGroup{title:I18n.tr('Time & date');visible:root.entry.type==='personalclock' && win.editorPage==='date'
ConfigSwitch{text:I18n.tr('12-hour clock');checked:!!root.entry.clock12Hour;onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clock12Hour:value})}
ConfigSwitch{text:I18n.tr('Show seconds');checked:!!root.entry.clockSeconds;onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockSeconds:value})}
TahoeField{Layout.fillWidth:true;text:root.entry.clockFormat || '';placeholderText:I18n.tr('Custom time format');onEditingFinished:WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockFormat:text.trim()})}
ConfigSwitch{text:I18n.tr('Show date');checked:root.entry.clockDate ?? (root.entry.variant!=='minimal');onToggled:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockDate:value})}
RowLayout{visible:root.entry.clockDate ?? (root.entry.variant!=='minimal');Layout.fillWidth:true
       Text{text:I18n.tr('Date position');color:Theme.textPrimary;Layout.fillWidth:true}
       TahoeCombo{model:['Above time','Below time'];currentIndex:(root.entry.clockDatePosition || (root.entry.variant==='stacked' ? 'below':'above'))==='below' ? 1:0;onActivated:i=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockDatePosition:i ? 'below':'above'})}
      }
TahoeField{visible:root.entry.clockDate ?? (root.entry.variant!=='minimal');Layout.fillWidth:true;text:root.entry.clockDateFormat || '';placeholderText:I18n.tr('Custom date format');onEditingFinished:WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockDateFormat:text.trim()})}
ConfigSlider{visible:root.entry.clockDate ?? (root.entry.variant!=='minimal');text:I18n.tr('Date size');from:10;to:72;decimals:0;value:root.entry.clockDateSize || 14;onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockDateSize:Math.round(value)})}
ConfigSlider{visible:root.entry.clockDate ?? (root.entry.variant!=='minimal');text:I18n.tr('Date spacing');from:0;to:40;decimals:0;value:root.entry.clockDateGap ?? 6;onMoved:value=>WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{clockDateGap:Math.round(value)})}
}
EditorGroup{title:I18n.tr('Clock');visible:root.entry.type==='clock' && win.editorPage==='content'
RowLayout{visible:root.entry.type==='clock';Layout.fillWidth:true
      Text{text:I18n.tr('Clock');color:Theme.textPrimary;Layout.fillWidth:true}
      TahoeCombo{model:['Analog','Digital'];currentIndex:root.entry.variant==='digital' ? 1:0;onActivated:i=>{WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,{variant:i===1 ? 'digital':'analog'});if(i===0 && root.entry.size!=='s')WidgetState.resizeWidget(WidgetState.editingZone,WidgetState.editingId,'s')}}
     }
}
     WidgetDetailsEditor{visible:win.editorPage==='content';entry:root.entry}
CreativeWidgetEditor{
      visible:['image','musicsticker','textsticker','lyricssticker'].includes(root.entry.type)
      Layout.fillWidth:true;entry:root.entry;editorPage:win.editorPage
      onChooseFile:role=>win.chooseAsset(role)
      onChooseFolder:folderPicker.open()
     }
     }
    }
     Rectangle{anchors{left:parent.left;right:parent.right;bottom:parent.bottom;bottomMargin:70;leftMargin:24;rightMargin:24}
height:1;color:Theme.isLight ? '#14000000':'#16ffffff'}
     RowLayout{anchors{left:parent.left;right:parent.right;bottom:parent.bottom;margins:20}spacing:10
      Item{Layout.fillWidth:true}
      TahoeButton{text:I18n.tr('Done');highlighted:true;onClicked:win.finish(false)}
     }
   }
   Shortcut{sequence:'Escape';enabled:!win.nativeDialogVisible;onActivated:win.finish(false)}
   FileDialog{
    id:picker;modality:Qt.WindowModal;currentFolder:'file://'+Quickshell.env('HOME')+'/Pictures'
    onAccepted:win.acceptAssets(Array.from(selectedFiles))
   }
   FolderDialog{
    id:folderPicker;modality:Qt.WindowModal;title:I18n.tr('Choose media folder')
    currentFolder:root.entry.mediaFolder ? 'file://'+root.entry.mediaFolder:'file://'+Quickshell.env('HOME')+'/Pictures'
    onAccepted:win.acceptFolder(selectedFolder)
   }
   Process{
    id:audioMetadata;property string path:'';property string requested:'';property string editingId:''
    onStarted:{requested=path;editingId=WidgetState.editingId}
    command:['@@python@@/bin/python3',Quickshell.shellDir+'/tools/widget-media.py','metadata',path]
    stdout:StdioCollector{onStreamFinished:{
     if(!root.entry || audioMetadata.requested!==root.entry.audioFile || audioMetadata.editingId!==WidgetState.editingId)return
     try{const m=JSON.parse(text),changes={}
if(!root.entry.musicTitle && m.title)changes.musicTitle=m.title;if(!root.entry.musicArtist && m.artist)changes.musicArtist=m.artist;if(!root.entry.musicDescription && m.album)changes.musicDescription=m.album;WidgetState.configure(WidgetState.editingZone,WidgetState.editingId,changes)}catch(error){}
    }}
   }

  }
 }
}
