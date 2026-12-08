"""Review untouched Godot run evidence. Exit nonzero for failed machine gates.
Art, exact triangle intersections, and human motion review remain separate.
Usage: python tools/review_quality.py reports [--no-render]
"""
import argparse, hashlib, json, statistics
from pathlib import Path

def read(p):
    return json.loads(p.read_text(encoding='utf-8-sig'))

def inspect(root, render=True):
    gates={}; reports={}
    def check(key,value):gates[key]=bool(value)
    for name in ('test','reverse')+ (('render-result',) if render else ()):
        result=read(root/(name+'.json'))
        motion=read(root/(name+'-motion.json'))
        depth=read(root/(name+'-depth.json'))
        pose=read(root/(name+'-swim-pose.json'))
        trace=read(root/(name+'-shore.json'))
        check(name+'/assertions',all(result['checks'].values()))
        check(name+'/depth',depth['sample_count']>=1025 and depth['missing']==0 and depth['minimum_center_depth']>=2.4 and depth['jump_zone_depth']>=2 and depth['max_geometry_error_m']<0.035 and depth['shallow_sample_count']>0)
        picked=motion['selected']
        selected=[c for c in motion['candidates'] if c['clip'] in picked]
        check(name+'/actual_sword',motion['equipment_meshes']==1 and motion['geometry_samples']>=12 and len(selected)==2 and all(c['sword_motion_m']>.08 for c in selected))
        check(name+'/motion_proxy',motion['proxy_admitted'] and motion['live_frames']>15 and motion['live_severe_frames']==0 and all(c['severe_frames']==0 for c in selected))
        swimmers=[r for r in trace if r['state']=='swim']
        check(name+'/trace_exists',len(swimmers)>=60 and result['swim_entries']==1 and result['swim_exits']==1)
        check(name+'/dry_guard',all(r['depth']>0.08 for r in swimmers) and result['shore_max_dry_swim_frames']==0)
        check(name+'/weapon_stowed',all(not r['gear_visible'] for r in trace if r['state'] in ('swim','shore_exit','wade')))
        check(name+'/swim_actual_geometry',pose['candidate']['valid'] and pose['candidate']['frames']>=150 and pose['candidate']['penetration_frames']==0 and pose['live_samples']>=60 and pose['live_penetration_frames']==0)
        check(name+'/shore_actual_geometry',result['shore_hazard_frames']==0 and result['shore_dry_geometry_frames']==0 and all(r['geometry']['head']['dry_fraction']==0 and r['geometry']['torso']['dry_fraction']==0 for r in swimmers))
        transition=[r for r in trace if r['state']=='shore_exit']
        check(name+'/shore_transition',result['shore_exit_count']==1 and len(transition)>=7 and all(r['clip']!='River_Swim_Authored' for r in transition) and abs(transition[-1]['pitch'])<.22)
        # Time under exit threshold in consecutive actual physics frames.
        run=longest=0
        for row in trace:
            run=run+1 if row['state']=='swim' and row['depth']<=.72 else 0
            longest=max(longest,run)
        check(name+'/exit_latency',longest<=6)
        last_swim=max((i for i,r in enumerate(trace) if r['state']=='swim'),default=-1)
        after=trace[last_swim+1:]
        check(name+'/wade_then_dry',last_swim>=0 and any(r['state']=='wade' and abs(r['pitch'])<.12 for r in after) and any(r['state']=='land' and r['depth']<=.08 and r['grounded'] for r in after))
        stable=[r for r in swimmers if r['depth']>=1.25 and abs(r['pitch'])>1.15]
        submerged=sum(bool(r['head']['below_surface']) for r in stable)
        reports[name]={'depth_m':depth['minimum_center_depth'],'ray_count':depth['sample_count'],'geometry_error_m':depth['max_geometry_error_m'],'attack_samples':sum(c['samples'] for c in motion['candidates']),'selected':picked,'min_selected_clearance_m':min(c['min_clearance_m'] for c in selected) if selected else None,'live_proxy_min_m':motion['live_min_clearance_m'],'live_severe':motion['live_severe_frames'],'swim_pose':{k:pose[k] for k in ('live_samples','live_penetration_frames','live_min_clearance_m')},'legacy_pose_bad':pose['legacy']['penetration_frames'],'new_pose_bad':pose['candidate']['penetration_frames'],'shore_exit_count':result['shore_exit_count'],'shore_hazard_frames':result['shore_hazard_frames'],'trace_frames':len(trace),'shallow_swim_max_frames':longest,'swim_distance_m':result['swim_distance'],'stable_swim_head_submerged_fraction':submerged/max(1,len(stable))}
    if render:
        from PIL import Image
        rows=[];hashes=set()
        for path in sorted((root/'captures').glob('*.png')):
            image=Image.open(path).convert('RGB');w,h=image.size
            digest=hashlib.sha256(path.read_bytes()).hexdigest();hashes.add(digest)
            roi=image.crop((int(w*.1),int(h*.35),int(w*.9),int(h*.92))).resize((320,180))
            pixels=list(roi.getdata())
            l=sorted((.2126*r+.7152*g+.0722*b)/255 for r,g,b in pixels)
            sat=[(max(p)-min(p))/max(p) for p in pixels if max(p)>24]
            clip=sum(min(p)>=250 for p in pixels)/len(pixels)
            median_sat=statistics.median(sat) if sat else 0
            rows.append({'file':path.name,'width':w,'height':h,'sha256':digest,'luma_p05':l[int(len(l)*.05)],'luma_p50':statistics.median(l),'luma_p95':l[int(len(l)*.95)],'white_clip_fraction':clip,'median_saturation':median_sat,'alerts':[k for k,v in [('high_clip',clip>.02),('low_saturation',median_sat<.10)] if v]})
        check('render/distinct_images',len(rows)==17 and len(hashes)==17 and all(r['width']>=640 and r['height']>=360 and r['luma_p95']-r['luma_p05']>.06 for r in rows))
        check('render/movie_exists',(root/'river-demo.mp4').is_file() and (root/'river-demo.mp4').stat().st_size>100000)
        reports['images']=rows
    return {'machine_gates':gates,'machine_pass':all(gates.values()),'reports':reports,'art':'PENDING REVIEW','exact_self_intersection':'NOT RUN','gpu_performance':'NOT RUN'}

if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('root',type=Path);ap.add_argument('--no-render',action='store_true');args=ap.parse_args()
    result=inspect(args.root,not args.no_render)
    (args.root/'quality-review.json').write_text(json.dumps(result,indent=2),encoding='utf8')
    for name,ok in result['machine_gates'].items():print('QUALITY_GATE',name,'PASS' if ok else 'FAIL')
    print('QUALITY_REVIEW',result['machine_pass'],'ART PENDING REVIEW')
    raise SystemExit(0 if result['machine_pass'] else 1)
