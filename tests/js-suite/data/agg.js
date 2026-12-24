const L=require("fs").readFileSync(process.argv[2],"utf8").split("\n").filter(l=>l.startsWith("ferbrowser: jsprof"));
let T={ms:0,steps:0,find:0,walk:0,find_ms:0,idx:0,idx_ms:0},K={};
for(const l of L){const g=k=>+(l.match(new RegExp(" "+k+"=([0-9.]+)"))||[0,0])[1];
 for(const k in T)T[k]+=g(k);
 const t=(l.match(/top=(.*)$/)||[0,""])[1];for(const p of t.split(",")){const[a,b]=p.split(":");if(a)K[a]=(K[a]||0)+ +b;}}
const top=Object.entries(K).sort((a,b)=>b[1]-a[1]).slice(0,10);
console.log(L.length,"lines",JSON.stringify(T));
console.log("share lookup %",((T.find_ms+T.idx_ms)/T.ms*100).toFixed(1),"avg walk",(T.walk/T.find).toFixed(1));
console.log("top10 (sum of per-line top10)",top.map(x=>x.join(":")).join(","));
