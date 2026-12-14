// Where the parts of a sleeping guard go, starting from the first frame of its movement. The front is +Z here.
// p[part] = { p: place of its joint, q: how it is turned }. _move(parts, by), _turn(parts, round whose joint, angles).
// Look at them with tools/sleep/build.py; that also writes src/shared/SleepPoses.luau.
const PI=Math.PI,V=(x,y,z)=>new T.Vector3(x,y,z),E=(x,y,z)=>new T.Quaternion().setFromEuler(new T.Euler(x,y,z))
const SLEEP={
 pendulowl(p){const all=Object.keys(p).filter(n=>n!=='pendulum');p._move(all,[0,-2.32,0]);p._turn(['head','blink0','blink1'],'head',[.42,0,.34]);p.pendulum.p.set(0,.2,.7);p.pendulum.q.copy(E(-PI/2,0,0));for(const s of[1,-1]){const w=p[s>0?'wing1':'wing-1'];w.q.copy(E(.1,s*.35,s*-.02));w.p.add(V(s*.02,-.1,.15))}},
 eelectra(p){const Q=2.25,bend=(n,base)=>{const z=base??p[n].p.z,s=3.2-z,a=s/Q,x=-.54;const c=V(x-Q+Q*Math.cos(a),0,-Q*Math.sin(a)+1.2),o=p[n];return{c,a}};for(const n of['tail5','tail4','tail3','tail2','tail1','tail0']){const{c,a}=bend(n);p[n].p.set(c.x,p[n].p.y-.76,c.z);p[n].q.copy(E(0,a,0))}for(const n of['body','head','blink0','blink1','fin1','fin-1']){p[n].p.z-=2;p[n].p.y-=.76}p._turn(['head','blink0','blink1'],'head',[.16,0,0])},
 stingjet(p){for(const n in p)if(!/^leg|^_/.test(n))p[n].p.y-=1.12;for(const s of[1,-1])for(let k=0;k<4;k++){const a=p[`leg${s>0?'':'-'}1${k}`],b=p[`leg${s>0?'':'-'}1${k}_low`];a.p.y=.5;a.q.copy(E(0,0,-s*.5));b.p.set(a.p.x-s*2.17*Math.cos(.5),.5+2.17*Math.sin(.5),b.p.z);b.q.copy(E(0,0,-s*.12))}p._turn(['tail','turbine'],'tail',[.15,0,1.12]);for(const s of[1,-1]){p[s>0?'claw1':'claw-1'].q.copy(E(.04,s*.42,0))}},
 prowlaser(p){for(const n of['body','neck','head','jaw','tail0','tail1','tail2'])p[n].p.y-=2.1;for(const s of[1,-1]){const k=s>0?'1':'-1',x=-s;let a=p['front'+k];a.p.set(x*.95,.9,2.3);a.q.copy(E(1.3,0,0));a=p['front'+k+'_low'];a.p.set(x*1.0,.42,.85);a.q.copy(E(-1.5,0,0));p['front'+k+'_foot'].p.set(x*1.0,.27,2.35);a=p['back'+k];a.p.set(x*1.05,.95,-1.5);a.q.copy(E(-1.25,0,0));a=p['back'+k+'_low'];a.p.set(x*1.25,.42,0);a.q.copy(E(1.5,0,0));p['back'+k+'_foot'].p.set(x*1.25,.27,-1.1)}p._turn(['neck','head','jaw'],'neck',[.5,-.3,0]);p._turn(['head','jaw'],'head',[-.28,-.3,.12]);p._move(['head','jaw'],[0,.12,0]);p._turn(['tail0','tail1','tail2'],'tail0',[-.35,.35,0]);p._turn(['tail1','tail2'],'tail1',[.25,.75,0]);p._turn(['tail2'],'tail2',[-.6,.8,1.2])},
 cosmowhale(p){p._move(Object.keys(p).filter(n=>n!=='halo'),[0,-1.35,0]);p.halo.p.set(0,.9,.1);p.halo.q.copy(E(-PI/2,0,0));p._turn(['tail0','tail1'],'tail0',[-.3,.12,0]);p._turn(['tail1'],'tail1',[-.28,.15,0]);for(const s of[1,-1])p._turn([s>0?'fin1':'fin-1'],s>0?'fin1':'fin-1',[0,0,s*.3])},
 snailspring(p){p._turn(['head','blink0','blink1'],'head',[.3,0,0]);p._move(['head','blink0','blink1'],[0,-.1,-.9]);p._move(['tail'],[0,0,.5])},
 jellywatt(p){const down=2.1;p._move(['body','blink0','blink1'],[0,-down,0]);p._move(['plug'],[0,-down,0]);p._turn(['plug'],'plug',[-1.15,0,0]);for(let i=0;i<8;i++){const a=p['arm'+i],k=Math.atan2(a.p.x,a.p.z),o=.95+.12*(i%3);a.p.y-=down;a.q.copy(new T.Quaternion().setFromAxisAngle(V(-Math.cos(k),0,Math.sin(k)),o))}},
 moltmole(p){p._move(['body','drill','claw1','claw-1'],[0,-.2,0]);p._turn(['drill'],'drill',[.42,0,0]);for(const s of[1,-1])p._turn([s>0?'claw1':'claw-1'],s>0?'claw1':'claw-1',[.45,0,s*.1])},
 lazerpent(p){const Q=2.3;for(let i=0;i<6;i++){const t=p['tail'+i],a=(3.3-t.p.z)/Q;t.p.set(-Q+Q*Math.cos(a),t.p.y,1.2-Q*Math.sin(a));t.q.copy(E(0,a,0))}p._move(['body','neck','head','jaw'],[0,0,-2.1]);p._move(['neck','head','jaw'],[0,-.7,0]);p._turn(['neck','head','jaw'],'neck',[1.1,.25,0]);p._turn(['head','jaw'],'head',[-.95,.3,0])},
 beamantis(p){p._move(Object.keys(p),[0,-2.1,0]);for(const l of['front','back'])for(const s of[1,-1]){const n=l+(s>0?'1':'-1')+'_low';p._turn([n],n,[0,0,-s*1.05])}for(const s of['','-'])p._turn(['arm'+s+'1'],'arm'+s+'1',[.8,0,0])}
}

// Breathing in, starting from the sleeping pose. chest: parts that swell, by: how much, from: the height that stays in place.
// still: parts that don't move. Everything else moves along with the chest. more(p): what else moves, like a head that lifts.
const BREATH={
 pendulowl:{chest:['body'],by:.07,still:/^pendulum/,more:p=>{p._turn(['head','blink0','blink1'],'head',[-.1,0,0]);for(const s of[1,-1])p._turn(['wing'+s],'wing'+s,[0,0,s*.1])}},
 snailspring:{chest:['shell'],by:.07,from:.66,still:/^(body|tail)/,more:p=>{p._turn(['head','blink0','blink1'],'head',[-.1,0,0]);p._move(['head','blink0','blink1'],[0,.04,.12])}},
 jellywatt:{chest:['body'],by:.07,from:.3,still:/^plug/,more:p=>{}},
 eelectra:{chest:['body','tail5','tail4','tail3'],by:.09,still:/^tail[012]/,more:p=>{p._turn(['head','blink0','blink1'],'head',[-.09,0,0]);for(const s of[1,-1])p._turn(['fin'+s],'fin'+s,[0,0,s*.14])}},
 moltmole:{chest:['body'],by:.05,from:1,still:/^wheel/,more:p=>{p._turn(['drill'],'drill',[-.08,0,0]);for(const s of[1,-1])p._turn(['claw'+s],'claw'+s,[-.1,0,0])}},
 stingjet:{chest:['body'],by:.07,from:.5,still:/^leg/,more:p=>{p._turn(['tail','turbine'],'tail',[.05,0,0]);for(const s of[1,-1])p._turn(['claw'+s],'claw'+s,[-.04,s*.06,0])}},
 lazerpent:{chest:['body','tail5','tail4','tail3'],by:.09,still:/^tail[012]/,more:p=>{p._turn(['neck','head','jaw'],'neck',[-.07,0,0])}},
 beamantis:{chest:['body'],by:.05,from:.9,still:/^(front|back)/,more:p=>{for(const s of[1,-1])p._turn(['arm'+s],'arm'+s,[-.1,0,0])}},
 prowlaser:{chest:['body'],by:.07,from:.6,still:/^(front|back)/,more:p=>{p._turn(['head','jaw'],'head',[-.06,0,0])}},
 cosmowhale:{chest:['body'],by:.055,still:/^halo/,more:p=>{p._turn(['tail0','tail1'],'tail0',[.07,0,0]);for(const s of[1,-1])p._turn(['fin'+s],'fin'+s,[0,0,-s*.12])}}
}
// The same maths as Motion.breath and Motion.zzz in the game
const breath=t=>{const u=t/4.2%1,s=x=>x*x*(3-2*x);return u<.4?s(u/.4):u<.85?1-s((u-.4)/.45):0}
const zzz=(t,i)=>{const u=((t/4.2+i/3)%1+1)%1;return{x:.35+.3*u+.06*Math.sin(u*9+i*2),y:u*.8,size:.09+.2*u,alpha:Math.min(1,u/.15,(1-u)/.3)}}
