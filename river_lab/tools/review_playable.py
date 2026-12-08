"""Independent review of actual two-bank battle traces and untouched viewport images."""
import argparse, hashlib,json,statistics
from fractions import Fraction
from pathlib import Path
def load(p):return json.loads(p.read_text(encoding='utf-8-sig'))
def main(root):
    gates={};details={}
    def gate(k,condition):gates[k]=bool(condition)
    for stem in ['battle-forward','battle-reverse','battle-render']:
        r=load(root/(stem+'.json'))
        events=r['hit_events'];hp={'hero':100,'guard_a':64,'guard_b':64}
        keys=set();valid=True;guard_defeats=[];enemy_hits={'guard_a':0,'guard_b':0}
        for e in events:
            k=(e['from'],e['swing'],e['to'])
            lower=.32 if e['clip']=='1H_Melee_Attack_Stab' else (.30 if e['clip'] in ('Slime_Bounce','Fox_Pounce') else .25)
            valid &= k not in keys and e['from']!=e['to'] and e['before']==hp[e['to']] and 0<e['damage']<=34 and e['after']==max(0,e['before']-e['damage'])
            valid &= lower<=e['normalized_time']<=.64 and e['range_m']<=1.72 and e['blade_gap_m']<=e['contact_limit_m'] and e['contact_limit_m']==(.22 if e['from']=='hero' else .12) and e['same_dry_bank']
            keys.add(k);hp[e['to']]=e['after']
            if e['to']=='hero':enemy_hits[e['from']]+=1
            if e['after']==0 and e['to']!='hero':
                guard_defeats.append(e['to'])
                valid &= (not e['crossed_river']) if e['to']=='guard_a' else bool(e['crossed_river'])
        gate(stem+'/scene',all(r['checks'].values()))
        gate(stem+'/actual_damage',valid and hp['hero']==r['hero_hp']>0 and hp['guard_a']==hp['guard_b']==0 and all(v>=1 for v in enemy_hits.values()))
        gate(stem+'/sequence',guard_defeats==['guard_a','guard_b'] and r['near_defeat_s']<r['water_entry_s']<r['dry_exit_s']<r['far_defeat_s'])
        life=r['river_life'];gate(stem+'/living_water',life['fish_count']==10 and min(life['fish_travel_m'])>2 and life['fish_invalid_frames']==0 and life['foam_invalid_frames']==0 and life['spray_active_frames']>100 and life['rock_contact_max_m']<.12)
        pose=load(root/(stem+'-swim-pose.json'));trace=load(root/(stem+'-shore.json'))
        swim=[x for x in trace if x['state']=='swim']
        gate(stem+'/v04_swim_guard',pose['live_penetration_frames']==0 and len(swim)>=60 and all(t['geometry']['head']['dry_fraction']==0 and t['geometry']['torso']['dry_fraction']==0 and not t['gear_visible'] for t in swim))
        motion=load(root/(stem+'-motion.json'));enemies=load(root/(stem+'-enemy-motion.json'))
        gate(stem+'/motion',motion['proxy_admitted'] and motion['live_severe_frames']==0 and len(r['hero_hit_clips'])>=2 and r['attack_blends']>=4)
        gate(stem+'/creatures',[e['species'] for e in enemies]==['slime','fox'] and all(e['pose_samples']>200 and e['pose_motion']>.01 and e['contact_samples']>100 and e['source_ok'] and e['source_bones']>=10 and e['skin_samples']>50 and e['strike_samples']>=10 and {'Enemy_Idle','Enemy_Move','Enemy_Attack','Enemy_Death'}.issubset(set(e['source_clips'])) and e['attack_displacement_m']>.10 and e['max_wet_depth_m']<.08 and e['death_finished'] for e in enemies))
        gate(stem+'/hitstop',r['hitstop_count']==len(events) and 2*len(events)<=r['hitstop_frames']<=4*len(events) and all(e['telegraph_frames']>10 for e in enemies))
        gate(stem+'/fish_response',life['flee_events']>0 and life['regroup_events']>0 and life['max_avoidance_m']>.12 and life['reed_clusters']>=6)
        gate(stem+'/bank_whitewater',r['shore_whitewater']['pass'] and r['shore_whitewater']['banks']==2 and r['shore_whitewater']['segments']==188 and r['shore_whitewater']['dry_samples']==0)
        gate(stem+'/upright_water_idle',r['abilities']['tread_stable_samples']>=12 and r['abilities']['tread_max_pitch_rad']<.28 and r['abilities']['tread_head_clearance_m']>.10 and r['abilities']['tread_bad_frames']==0 and r['abilities']['tread_resume_count']>=1)
        gate(stem+'/sprint_swim',r['checks']['water_sprint'] and r['abilities']['swim_sprint_speed_mps']>r['abilities']['swim_normal_speed_mps']*1.35)
        gate(stem+'/cute_original_rigs',r['checks']['cute_source_derivative'] and enemies[1]['cute_rig_bones']==2)
        gate(stem+'/death_cloud',r['checks']['death_smoke_cleanup'] and all(e['death_cleanup_ok'] and e['death_visual_hidden'] and e['death_smoke']['starts']==1 and e['death_smoke']['max_puffs']>=6 and e['death_smoke']['remaining_puffs']==0 for e in enemies))
        gate(stem+'/physics_samples',r['timing']['physics_cpu']['samples']>300 and r['timing']['physics_cpu']['p95_ms']>0)
        details[stem]={'hp':hp,'enemy_hits':enemy_hits,'event_count':len(events),'max_blade_gap_m':max(e['blade_gap_m'] for e in events),'life':life,'duration_s':r['time_s']}
    control=load(root/'os-input.json')
    gate('input/real_os_events',all(control['checks'].values()) and control['mode']=='manual' and control['checks']['os_sprint'] and control['checks']['os_right_mouse_bow'])
    ability=load(root/'abilities.json')
    gate('ability/actual_projectile_damage',all(ability['checks'].values()) and ability['archery']['fired']==2 and ability['archery']['hits']==1 and ability['archery']['blocked_shots']>=1)
    gate('ability/nock_rest',ability['archery']['nock_samples']>10 and ability['archery']['max_nock_error_m']<.01 and ability['archery']['max_rest_error_m']<.02)
    gate('input/aim_orbit_facing',control['checks']['aim_orbit_facing'] and control['abilities']['view_facing_bad']==0 and control['abilities']['view_arrow_backwards']==0 and control['abilities']['view_aim_yaw_bins']>=7)
    gate('input/drag_reticle',control['checks']['camera_drag_not_attack'] and control['checks']['camera_center_reticle'] and control['events']['mouse_attack']==1)
    gate('camera/real_shape_and_fade', 'CAMERA_V09 PASS' in (root/'camera-v09.log').read_text())
    gate('camera/authored_forest', 'CAMERA_MAP_V092 PASS' in (root/'camera-map-v092.log').read_text())
    gate('camera/medium_aim_framing',control['checks']['aim_composition'] and control['camera']['composition_bad']==0)
    gate('input/aim_pointer_recovery',control['checks']['aim_pointer_recovery'] and control['aim_capture_view_moved'])
    gate('gait/boot_mesh_slope_red','BOOT_GROUND_V094 FAIL' in (root/'boot-ground-red.log').read_text())
    gate('gait/boot_mesh_slope_green','BOOT_GROUND_V094 PASS' in (root/'boot-ground-green.log').read_text())
    gate('input/aim_walk_os',control['checks']['aim_walk_os'] and all(v>=18 for v in control['aim_walk_input_ticks'].values()))
    gate('gait/legacy_red','AIM_GAIT_V093 FAIL' in (root/'aim-gait-red.log').read_text())
    gate('gait/actual_foot_lock','AIM_GAIT_V093 PASS' in (root/'aim-gait-green.log').read_text())
    gate('gait/rendered_steps',len(list((root/'aim-gait-captures').glob('*.png')))==8 and (root/'aim-gait.mp4').stat().st_size>100000)
    gate('camera/real_forest_capture',all((root/'camera-map-captures'/(n+'.png')).is_file() for n in ['01-real-tree-occluded','02-real-tree-orbit']))
    gate('render/manual_captures', all((root/'os-captures'/(n+'.png')).is_file() for n in ['camera-orbit','bow-nocked-aim','bow-release']))
    details['ability']=ability['archery']
    movie=load(root/'battle-movie-info.json')
    stream=next(x for x in movie['streams'] if x['codec_type']=='video')
    gate('render/native_60fps',Fraction(stream['avg_frame_rate'])==60 and int(stream.get('nb_frames',0))>=int(load(root/'battle-render.json')['time_s']*58))
    from PIL import Image
    captures=sorted((root/'battle-captures').glob('*.png'))
    required=['01-near-encounter','02-near-enemy-hit','03-near-hero-hit','03a-near-smoke','04-near-defeated','05-run-to-river','06-jump','07-entry-splash','08-swim','08a-water-idle','09-shore-transition','10-wade','11-far-bank','12-far-enemy-hit','13-far-hero-hit','13a-far-smoke','14-far-defeated','15-fish-school','16-flowing-rapids']
    gate('render/phase_captures',[p.stem for p in captures]==required)
    hashes=set();image_stats=[]
    for p in captures:
        im=Image.open(p).convert('RGB');w,h=im.size;hashes.add(hashlib.sha256(p.read_bytes()).hexdigest())
        roi=im.crop((int(w*.1),int(h*.35),int(w*.9),int(h*.92))).resize((320,180));rgb=list(roi.getdata())
        luma=sorted((.2126*r+.7152*g+.0722*b)/255 for r,g,b in rgb)
        sats=[(max(pix)-min(pix))/max(pix) for pix in rgb if max(pix)>24]
        image_stats.append({'file':p.name,'size':[w,h],'p05':luma[int(len(luma)*.05)],'p95':luma[int(len(luma)*.95)],'white_clip_fraction':sum(min(pix)>=250 for pix in rgb)/len(rgb),'median_saturation':statistics.median(sats) if sats else 0})
    gate('render/distinct',len(hashes)==19 and all(s['p95']-s['p05']>.06 and s['size'][0]>=640 and s['size'][1]>=360 for s in image_stats))
    gate('render/movie',(root/'river-battle.mp4').is_file() and (root/'river-battle.mp4').stat().st_size>100000)
    result={'machine_pass':all(gates.values()),'gates':gates,'details':details,'image_metrics':image_stats,'visual_review':'PENDING REVIEW','exact_intersection':'NOT RUN','target_gpu':'NOT RUN'}
    (root/'battle-quality-review.json').write_text(json.dumps(result,indent=2),encoding='utf8')
    for k,v in gates.items():print('BATTLE_GATE',k,'PASS' if v else 'FAIL')
    print('BATTLE_QUALITY',result['machine_pass'],'gates',len(gates))
    raise SystemExit(0 if result['machine_pass'] else 1)
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('root',type=Path);main(p.parse_args().root)
