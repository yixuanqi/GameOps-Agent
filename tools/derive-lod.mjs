import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, prune } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import { writeFileSync } from 'node:fs';
const [source, out, report] = process.argv.slice(2);
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const triangles = (d) => d.getRoot().listMeshes().reduce((sum,m)=>sum+m.listPrimitives().reduce((n,p)=>n+(p.getMode()===4?Math.floor((p.getIndices()?.getCount()??p.getAttribute('POSITION').getCount())/3):0),0),0);
const original=await io.read(source); const before=triangles(original);
const attempts=[];
for(const [ratio,error] of [[0.12,0.025],[0.06,0.08],[0.025,0.2]]){
  const doc=await io.read(source);
  await doc.transform(weld(),simplify({simplifier:MeshoptSimplifier,ratio,error}),prune());
  const after=triangles(doc);
  attempts.push({ratio,error,before,after});
  console.log('LOD_CANDIDATE',JSON.stringify(attempts.at(-1)));
  if(after>0&&after<=60000){
    await io.write(out,doc);
    writeFileSync(report,JSON.stringify({status:'PASS_BUDGET_ONLY',source,before,after,attempts,visual_review:'PENDING'},null,2));
    process.exit(0);
  }
}
writeFileSync(report,JSON.stringify({status:'FAIL_BUDGET',source,before,attempts},null,2));
process.exit(1);
