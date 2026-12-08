"""Choose ONE real source sword; strip unused gear meshes, preserve all source node indices.
No fake weapon; source animation targets remain intact. A shield is not equipped in this lab."""
import json,re
def isolate(doc,binary,report):
    nodes=doc['nodes']; parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    def count(mesh):
        return sum(doc['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for p in mesh['primitives'] if p.get('mode',4)==4)
    inventory=[];selected=[]
    totals={'body':0,'Sword':0,'unused_equipment':0}
    for i,node in enumerate(nodes):
        if 'mesh' not in node:continue
        name=node.get('name','');mesh=doc['meshes'][node['mesh']];n=count(mesh)
        equipment=bool(re.search(r'sword|shield',name+' '+mesh.get('name',''),re.I))
        if equipment:
            chain=[];idx=i
            while True:
                nd=nodes[idx];chain.append({'node':idx,'name':nd.get('name',''),'translation':nd.get('translation'),'rotation':nd.get('rotation'),'scale':nd.get('scale'),'matrix':nd.get('matrix')})
                if idx not in parents:break
                idx=parents[idx]
            record={'name':name,'triangles':n,'skin':node.get('skin'),'ancestors':chain}
            if name.lower()=='1h_sword':
                selected.append(i);node['name']='RiverEquipmentSword';totals['Sword']+=n
                record['selected']=True
            else:
                node.pop('mesh');node.pop('skin',None);totals['unused_equipment']+=n;record['selected']=False
            inventory.append(record)
        else:totals['body']+=n
    assert len(selected)==1 and totals['Sword']==300,(selected,totals)
    result={'equipment_source_nodes':inventory,'triangle_totals':totals,'policy':'one authentic 1H sword, no shield, unused equipment mesh references removed; node indices preserved'}
    report.write_text(json.dumps(result,indent=2))
    print('EQUIPMENT_SELECTED',json.dumps(result),flush=True)
