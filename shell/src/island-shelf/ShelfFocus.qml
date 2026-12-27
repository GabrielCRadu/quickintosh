import QtQuick
import QtQuick.Layouts
import qs.services
Item{
 id:root
 objectName:'shelf-focus'
 // The tabs only choose what is shown. A phase that runs goes on behind the other one.
 property string viewed:PomodoroState.phase
 readonly property bool focusPhase:viewed==='work'
 readonly property bool running:PomodoroState.running && viewed===PomodoroState.phase
 readonly property color accent:focusPhase ? '#ffad22':'#8ce5c5'
 Connections{target:PomodoroState;function onPhaseChanged(){root.viewed=PomodoroState.phase}}
 function choosePhase(work){viewed=work ? 'work':PomodoroState.restPhase}
 function restart(){if(viewed==='work' && PomodoroState.phase==='work')PomodoroState.reset();else PomodoroState.restart(viewed)}
 function time(ms){const total=Math.ceil(ms/1000);return String(Math.floor(total/60)).padStart(2,'0')+':'+String(total%60).padStart(2,'0')}
 ColumnLayout{anchors.fill:parent;anchors.bottomMargin:4;spacing:8
  RowLayout{Layout.fillWidth:true
   ShelfButton{text:I18n.tr('Focus');selected:root.focusPhase;selectedColor:'#593a0a';foreground:root.focusPhase ? root.accent:'#a1a1a6';onClicked:root.choosePhase(true)}
   ShelfButton{text:I18n.tr('Break');selected:!root.focusPhase;selectedColor:'#234339';foreground:!root.focusPhase ? root.accent:'#a1a1a6';onClicked:root.choosePhase(false)}
  }
  ShelfRuler{Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:50;clip:true
   enabled:!root.running;accent:root.accent;label:I18n.tr('Session duration')
   minutes:PomodoroState.minutesFor(root.viewed);onChosen:value=>PomodoroState.setMinutes(root.viewed,value)
  }
  RowLayout{Layout.fillWidth:true;spacing:8
   ShelfButton{implicitWidth:36;implicitHeight:36;iconSize:18;selected:true;selectedColor:'#593a0a';foreground:root.accent;icon:root.running ? 'pause.png':'play.png';accessibleLabel:root.running ? I18n.tr('Pause timer'):I18n.tr('Start timer');onClicked:root.running ? PomodoroState.pause():PomodoroState.resume(root.viewed)}
   ShelfButton{implicitWidth:36;implicitHeight:36;iconSize:20;flat:true;icon:'notch/rotate-ccw.svg';accessibleLabel:I18n.tr('Reset timer');onClicked:root.restart()}
   Item{Layout.fillWidth:true}
   Text{text:root.time(PomodoroState.leftFor(root.viewed));color:root.accent;font.family:ShelfStyle.displayFamily;font.pixelSize:30;font.weight:Font.DemiBold}
  }
 }
}
