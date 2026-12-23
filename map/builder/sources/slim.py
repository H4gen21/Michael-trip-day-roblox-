"""Cuts the downloads down to what lies near the rides and writes it to data/: segment.parquet, building.parquet, signals.json and places.json.
usage: slim.py FOLDER   (with segment, building_route, infrastructure and place .parquet; run heights.py first)"""
import sys,json,re
import pyarrow.parquet as pq,shapely
from common import HERE,O,K,CX,lines,areas
D=sys.argv[1];OUT=HERE+'/../data/';ride=shapely.union_all(lines());AREA=shapely.union_all(areas());shapely.prepare(AREA)
def load(f,cols):
    T=pq.read_table(f'{D}/{f}.parquet',columns=cols+['geometry']);return T,shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K])
area=ride.buffer(560).union(AREA.buffer(60));shapely.prepare(area)
T,G=load('segment',['class','names','access_restrictions','bbox']);T=T.filter(shapely.intersects(area,G));pq.write_table(T,OUT+'segment.parquet',compression='zstd');print('segments',T.num_rows)
T=pq.read_table(D+'/building_route.parquet');pq.write_table(T,OUT+'building.parquet',compression='zstd');print('buildings',T.num_rows)
T,G=load('infrastructure',['class']);near=ride.buffer(60).union(AREA);S=[[round(float(v),7) for v in (g.x/(K*CX)+O[0],g.y/K+O[1])] for c,g in zip(T['class'].to_pylist(),G) if c=='traffic_signals' and g.geom_type=='Point' and near.intersects(g)]
json.dump(S,open(OUT+'signals.json','w'));print('signals',len(S))
# shops and public places that front the road, for the signs
KIND={'fuel':('gas_station','fueling_station'),'food':('restaurant','coffee_shop','casual_eatery','cafe','fast_food_restaurant','food_and_beverage_store','bar','bakery','food_court','dessert_shop'),
 'shop':('convenience_store','supermarket','grocery_store','electronics_store','fashion_and_apparel_store','hardware_home_and_garden_store','sporting_goods_store','pharmacy_and_drug_store','shopping','specialty_store','vehicle_parts_store','shopping_mall','department_store','furniture_store'),
 'motor':('automotive_service','auto_dealer','vehicle_dealer','vehicle_service'),'money':('bank_or_credit_union','financial_service'),
 'service':('personal_or_beauty_service','printing_service','laundry_service','wellness_service','gym','travel_service','animal_or_pet_service','dental_clinic'),
 'public':('hospital','elementary_school','high_school','middle_school','preschool','education','place_of_learning','college_university','specialty_school','government_office','christian_place_of_worship','muslim_place_of_worship','place_of_worship','police_station','post_office','train_station','hotel','lodging')}
kind={c:k for k,v in KIND.items() for c in v}
LOCAL=('family_service','stadium_arena','outpatient_care_facility','social_or_community_service','community_center','religious_organization')  # only shown in a neighbourhood that is built whole
T,G=load('place',['names','basic_category','confidence','operating_status']);near=ride.buffer(150).union(AREA);shapely.prepare(near);P=[];seen=[]
for s,g in sorted(zip(T.drop(['geometry']).to_pylist(),G),key=lambda t:-t[0]['confidence']):
    n=(s['names'] or {}).get('primary') or '';home=AREA.contains(g);k=kind.get(s['basic_category']) or ('public' if home and s['basic_category'] in LOCAL else None);k='fuel' if re.search(r'\bSPBU\b|[Pp]om [Bb]ensin',n) else k
    if not k or not near.intersects(g) or s['confidence']<(.5 if k=='fuel' or home else .7) or 'closed' in str(s['operating_status']): continue
    far=ride.distance(g)
    if far>(150 if k=='fuel' or s['basic_category'] in('shopping_mall','hospital','college_university') else 60) and not home: continue
    if not re.search('[A-Za-z]',n) or not n.isascii() or re.search(r'\d{7}',n): continue  # no telephone numbers
    n=re.split(r'\s[-|~•]\s|\s*[(,]',n.strip())[0].strip()
    if not 2<len(n)<=34: continue
    key=re.sub('[^a-z0-9]','',n.lower())
    if any(k2==key and shapely.distance(g,g2)<90 for k2,g2 in seen): continue
    seen.append((key,g));P.append([n,round(g.x,1),round(g.y,1),k,s['basic_category'] or ''])
json.dump(P,open(OUT+'places.json','w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'));print('places',len(P))
