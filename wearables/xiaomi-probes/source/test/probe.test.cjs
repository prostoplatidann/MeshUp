const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const profiles = require('../profiles.json')

function boot(profile, response) {
  const scrolled=[]
  const resolve=value=>typeof value==='function'?value():value
  const ctx=vm.createContext({
    console,
    $app_require$(name) {
      assert.equal(name,'@app-module/system.device','no phone or networking APIs allowed')
      return { getInfo(p){ response ? p.success(response) : p.fail() } }
    },
    aiot:{
      __ce__(tag, opts, children) {
        const a=opts.__opts__||{}
        return {tag, classes:resolve(a.classList)||[], value:resolve(a.value)||'',
          click:a.events&&a.events.click, children:children.flat(Infinity).filter(Boolean)}
      },
      __ci__(opts, render){return resolve(opts.__opts__.shown)?render():[]},
      __cf__(opts, render){return resolve(opts.__opts__.exp).flatMap((item,i)=>render(i,item))}
    }
  })
  const build=path.join(__dirname,'../.projects',profile.key,'build')
  function run(file) {
    const s=fs.readFileSync(path.join(build,file),'utf8')
    assert.ok(s.startsWith('export default function('))
    const fn=vm.runInContext('('+s.replace(/^export default /,'')+')',ctx)
    const exp={}
    fn(ctx,ctx,ctx,exp,()=>{})
    if(exp.entry) exp.entry(exp)
    return exp.default
  }
  const app=run('app.js')
  assert.equal(app.manifest.package,profile.id)
  assert.equal(app.manifest.config.designWidth,profile.width)
  assert.equal(app.manifest.router.entry,'pages/probe')
  const def=run(app.manifest.router.entry+'/index.js')
  const view=Object.assign({$element(){return {scrollTo(o){scrolled.push(o.top)}}}},def,def.data)
  view.onInit()
  const render=()=>def.template(view)
  const find=(tree, p)=>p(tree) ? tree : tree.children.map(n=>find(n,p)).find(Boolean)
  const text=n=>[n.value,...n.children.map(text)].filter(Boolean).join('\n')
  function click(className,n=0){
    const hits=[]
    function walk(node){
      if(node.classes.includes(className)&&node.click) hits.push(node)
      node.children.forEach(walk)
    }
    walk(render())
    assert.ok(hits[n],className)
    hits[n].click({})
  }
  return {view, def, render, click, scrolled, visible:()=>text(render()), find}
}
for(const p of profiles) {
  test(p.model+' boots, reports shape and handles two touch targets',()=>{
    const r=boot(p,{screenWidth:p.width,screenHeight:p.height,screenShape:'rect'})
    assert.match(r.visible(),new RegExp(p.width+' × '+p.height+' px'))
    assert.match(r.visible(),/Размер совпал · rect/)
    r.click('hit',0)
    r.click('hit',0)
    assert.match(r.visible(),/Лево: ✓\nПраво: ✓\nЗафиксировано: 2 из 2/)
    assert.equal(r.view.onBackPress(),false)
  })
  test(p.model+' demo uses fixture only, navigates and displays complete homework',()=>{
    const r=boot(p,{screenWidth:212,screenHeight:520,screenShape:'pill-shaped'})
    assert.match(r.visible(),/Профиль отличается/)
    r.click('tab')
    assert.match(r.visible(),/ДЕМО · ВЫМЫШЛЕННЫЕ ДАННЫЕ/)
    assert.match(r.visible(),/Литература/)
    r.click('lesson',0)
    assert.match(r.visible(),/ДОМАШНЕЕ ЗАДАНИЕ\nРешить № 122–124\.\nПодготовить решение/)
    assert.equal(r.view.onBackPress(),true)
    assert.match(r.visible(),/Литература/)
    assert.equal(r.scrolled.at(-1),0)
  })
}
test('missing device API data does not prevent an independent demo',()=>{
  const r=boot(profiles[0],null)
  assert.match(r.visible(),/Нет ответа/)
  r.click('tab')
  assert.match(r.visible(),/Алгебра/)
})
