// SPDX-License-Identifier: AGPL-3.0-or-later
import {build} from 'esbuild';
import {readFileSync, writeFileSync} from 'node:fs';
const read=p=>readFileSync(p,'utf8').replaceAll('\r\n','\n');
const result=await build({entryPoints:['installer.ts'],bundle:true,platform:'browser',target:'chrome100',minify:true,write:false});
const notices=['LICENSE',...['@noble/ciphers','@noble/hashes','fflate','long','protobufjs'].map(p=>'node_modules/'+p+'/LICENSE')].map(p=>p+'\n'+read(p)).join('\n\n');
const escaped=notices.replaceAll('&','&amp;').replaceAll('<','&lt;');
const js=result.outputFiles[0].text.replace(/<\/script/gi,'<\\/script');
writeFileSync('installer.html',read('page.html').replace('__LICENSES__',()=>escaped).replace('__CODE__',()=>js));
