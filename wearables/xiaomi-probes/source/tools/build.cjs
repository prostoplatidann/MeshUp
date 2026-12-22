const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const root=path.join(__dirname,'..')
const profiles=require('../profiles.json')
const jsMode=process.argv.includes('--js')
for (const p of profiles) {
  const project=path.join(root,'.projects',p.key)
  const src=path.join(project,'src')
  fs.mkdirSync(project,{recursive:true})
  fs.cpSync(path.join(root,'template'),src,{recursive:true})
  fs.writeFileSync(path.join(project,'package.json'),JSON.stringify({
    name:'meshup-'+p.key+'-probe',version:'0.1.0',private:true
  },null,2))
  const link=path.join(project,'node_modules')
  if (!fs.existsSync(link)) fs.symlinkSync(path.join(root,'node_modules'),link,'junction')
  fs.writeFileSync(path.join(src,'manifest.json'),JSON.stringify({
    package:p.id, name:p.appName, versionName:'0.1.0', versionCode:1, minPlatformVersion:1200,
    simulationVersion:'default', icon:'/common/logo.png', deviceTypeList:['watch'],
    features:[{name:'system.device'}],
    config:{logLevel:'off',designWidth:p.width},
    router:{entry:'pages/probe',pages:{'pages/probe':{component:'index'}}},
    display:{backgroundColor:'#000000'}
  },null,2))
  fs.writeFileSync(path.join(src,'config-watch.json'),'{}\n')
  fs.writeFileSync(path.join(src,'common/profile.js'),'export default '+JSON.stringify(p)+'\n')
  const ux=path.join(src,'pages/probe/index.ux')
  const body=p.width-p.inset*2
  const items={BODY:body, HALF:Math.floor((body-10)/2), INNER:body-30,
    BUTTON:Math.floor((body-40)/2),SCROLL:p.height-174}
  const out=fs.readFileSync(ux,'utf8').replace(/%%([A-Z]+)%%/g,(_,name)=> {
    if (!(name in items)) throw new Error('Unknown geometry token '+name)
    return items[name]
  })
  fs.writeFileSync(ux,out)
  const args=[require.resolve('aiot-toolkit/lib/bin.js'),'build',...(jsMode?[]:['--enable-jsc'])]
  const r=spawnSync(process.execPath,args,{cwd:project,stdio:'inherit'})
  if (r.status!==0) process.exit(r.status||1)
  const packageName=p.id+'.debug.0.1.0.rpk'
  const rpk=path.join(project,'dist',packageName)
  const exportDir=path.join(root,jsMode?'dist-js':'dist')
  fs.mkdirSync(exportDir,{recursive:true})
  fs.copyFileSync(rpk,path.join(exportDir,'MeshUp-probe-'+p.key+(jsMode?'-js':'')+'-debug.rpk'))
}
