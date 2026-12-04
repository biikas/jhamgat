/* Prototype configuration only. Production limits must be enforced by the server. */
(() => {
  const key='jhamgat.design.config.v2';
  const defaults={version:1,showAllowance:true,showAllowanceCount:true,overrides:{},freeLimit:5,freeWindow:'week',plusLimit:50,aiEnabled:true,paywallEnabled:true,reviewEnabled:true,reviewDays:7,reviewOutings:2,reviewCooldown:120,dailyBudget:10,maxToolCalls:3,requestTimeout:30};
  const overridesValid=o=>!o||Object.entries(o).every(([id,v])=>/^demo-[a-z]+$/.test(id)&&Number.isInteger(v.limit)&&v.limit>=1&&v.limit<=100&&Number.isFinite(Date.parse(v.expiresAt))&&typeof v.reason==='string'&&v.reason.trim().length>0);
  const validate=c=>overridesValid(c.overrides)&&Number.isInteger(c.freeLimit)&&c.freeLimit>=1&&c.freeLimit<=100&&['day','week','month'].includes(c.freeWindow)&&Number.isInteger(c.plusLimit)&&c.plusLimit>=1&&c.plusLimit<=500&&c.reviewDays>=7&&c.reviewOutings>=2&&c.reviewCooldown>=90&&c.dailyBudget>0&&c.maxToolCalls>=1&&c.maxToolCalls<=5&&c.requestTimeout>=10&&c.requestTimeout<=60;
  let memory={...defaults};
  function read(){try{const c=JSON.parse(localStorage.getItem(key));if(c&&validate(c))memory={...defaults,...c};}catch{}return {...memory};}
  function save(c){if(!validate(c))throw new Error('Check limits and guardrails. Reviews require at least 7 days, 2 outings and a 90-day cooldown.');memory={...defaults,...c,version:read().version+1};try{localStorage.setItem(key,JSON.stringify(memory));}catch{}window.dispatchEvent(new CustomEvent('jhamgat-config'));return {...memory};}
  function reset(){return save({...defaults,version:read().version});}
  function windowFor(period,now=Date.now()){
    const offset=345*60000,d=new Date(now+offset);let start=Date.UTC(d.getUTCFullYear(),d.getUTCMonth(),d.getUTCDate());let end;
    if(period==='week'){start-=((d.getUTCDay()+6)%7)*86400000;end=start+7*86400000;}
    else if(period==='month'){start=Date.UTC(d.getUTCFullYear(),d.getUTCMonth(),1);end=Date.UTC(d.getUTCFullYear(),d.getUTCMonth()+1,1);}
    else end=start+86400000;
    return {key:period+':'+(start-offset),start:start-offset,end:end-offset};
  }
  function limitFor(accountId,now=Date.now()){const c=read(),o=c.overrides?.[accountId];return o&&Date.parse(o.expiresAt)>now?o.limit:c.freeLimit;}
  window.JhamgatConfig={limitFor,read,save,reset,defaults,validate,windowFor};
})();
