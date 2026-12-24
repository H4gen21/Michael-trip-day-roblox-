"""What players read instead of the real names of companies, schools and shops. ran chose this before the release (December 2026).
The map data keeps the real names, because the builders look places up by them. They change when a place file is written: by
all builders and by refresh_scripts.py, which also brings finished maps up to date. Only words that players can read are touched.

1. CHAINS: a sign that names one of these brands shows only the changed brand name.
2. WORDS: changed inside a longer text, such as the name of a ride.
3. Every other shop, school, hospital or office that is in the map data shows what it is: "Warteg", "Kopi", "Sekolah".
Streets, stations, stops, rivers, markets and government offices keep their names. To see what a map would show: brandnames.py FILE"""
import functools,glob,html,json,os,re
HERE=os.path.dirname(os.path.abspath(__file__))
CHAINS=[(re.compile(r'(?<![a-z])(?:%s)(?![a-z])'%p,re.I),n) for p,n in [
 ('pertamina','Pertamuani'),(r'burger ?king','Burger'),(r'pertamax turbo','Pertamaks Turbo'),('pertamax','Pertamaks'),('pertalite','Pertalait'),('dexlite','Deklit'),
 (r'shell(?! (?:script|sort))','Shall'),(r'v-power diesel','V-Pawer Diesel'),('v-power','V-Pawer'),(r'bp ultimate','BIPI Ultimat'),(r'bp 90','BIPI 90'),(r'bp 92','BIPI 92'),(r'bp|bp-akr','bipi'),
 (r"mcdonald'?s?|mcd|mc'd",'McDono'),('kfc','KFB'),('cfc','CFB'),(r'pizza hut delivery|phd(?:-pizza hut delivery)?','PHB'),(r'pizza hut','Pizza Hat'),(r"domino'?s(?: pizza)?",'Dominus'),
 ('starbucks','Starbak'),(r'kopi kenangan','Kopi Kenang'),('tomoro','Tomoru'),(r'fore coffee','Fora Coffee'),(r'the coffee bean','The Coffee Been'),('hokben|hoka hoka bento','HokBan'),('solaria','Solarina'),('richeese','Ricis'),
 (r"wendy'?s",'Wendi'),(r"carl'?s jr",'Karl'),(r'taco bell','Taco Bel'),(r'j\.?co','J.KO'),(r"dunkin'?",'Dangkin'),(r'krispy kre[ae]me?','Krispi Krim'),(r'holland bakery','Belanda Bakery'),('chagee','Cagi'),
 ('indomaret|indomart','Indomarket'),('alfa ?mart','Alfamarket'),('alfamidi','Alfamid'),('lawson','Lawsun'),(r'super ?indo','Superindah'),('hypermart','Hipermart'),('giant','Gian'),(r'farmers market','Petani Market'),(r'hari hari','Tiap Hari'),
 ('ikea','IKIA'),('decathlon','Dekatlon'),('azko|ace hardware','Asko'),(r'mitra ?10','Mitra 11'),(r'electronic city','Elektronik Kota'),(r'lotte ?mart(?: wholesale)?','Loti Mart'),('ramayana','Ramayani'),(r'plaza borobudur','Plaza Borobudul'),(r'gramedia world','Grama World'),
 (r'(?:bank )?bca|bank central asia','BCB'),(r'mandiri(?= (?:taspen|syariah))|bank mandiri','Bank Mandira'),(r'^bri(?![a-z])|kcp bri','BRO'),('bni','BNO'),(r'(?:bank )?btn','BTO'),(r'cimb(?: niaga)?','CIMA'),('danamon','Danamas'),(r'bank mega','Bank Mego'),('panin','Panen'),('uob','UBO'),('muamalat','Muamala'),
 (r'(?:bank )?bukopin','Bukopan'),('maybank','Maibang'),(r'china construction bank','Bank'),
 ('honda|ahass','Hondo'),('yamaha','Yamaho'),('suzuki','Suzuka'),('kawasaki','Kawasuki'),('vespa|piaggio','Vispa'),('toyota','Toyoto'),('daihatsu','Daihatsi'),('mitsubishi','Mitsubisa'),('nissan','Nisan'),(r'hyundai(?:_megadealerserpong)?','Hyunda'),
 ('byd','BYB'),('chery','Ceri'),('denza','Densa'),('bmw','BMV'),(r'(?<!.)mini(?!.)','Mino'),('jeep','Jip'),('peugeot','Pejo'),('citroen','Sitron'),(r'mercedes(?:-benz)?','Mersi'),('jaecoo','Jaiko'),(r'xpeng','Ekspeng'),
 ('mercure','Merkuri'),('ibis','ibus'),(r'fairfield(?: inn)?','Fairfeld'),('tentrem','Tentram'),('harris','Haris'),('jne','JNI'),(r'j&t','J&P'),(r'lion parcel','Singa Parcel'),(r'kimia farma','Kimia Farmasi'),
 (r'jakarta post','Jakarta Mail'),(r'kompas gramedia','Kompos Grama'),('kompas','Kompos'),('tribun','Tribune')]]
# also streets, rides and landmarks: only these words change, the rest of the text stays
WORDS=[(re.compile(r'(?<![a-z])(?:%s)(?![a-z])'%p,re.I),n) for p,n in [(r'summarecon mall serpong','Sumarekan Mall'),('summarecon|sumarecon','Sumarekan'),(r'mall @ alam sutera','Mall Alam Sutra'),(r'living world alam sutera|living world','Living Town'),('[æÆ]on|aeon','IYON'),
 (r'lippo mall','Lipo Mall'),(r'st\. moritz','St. Morris'),('atria(?= mall)','Atrium'),('eiger','Aiger'),(r'ibox','aiBoks'),(r'paramount(?= (?:land|plaza))','Paramon')]]
BINUS=re.compile(r'(?<![a-z])binus(?![a-z])',re.I)
KEEP=re.compile(r"^(?:stasiun(?! pompa)|st\. palmerah|halte|jalan|jl|jln|gang|kali\b|sungai|gerbang|rest area|tol|pasar|ps\.|jalur|museum kehutanan|monumen|kantor|kementerian|sekretariat|pengadilan|polres|polsek|pos |puskesmas|kpp|balai|komplek|kp\.|gedung (?:nusantara|manggala|[iv]+ manggala|arsip|kantin|mekanik|n$|olahraga|serbaguna)|auditorium|rumah susun|bundaran|terminal|sbr\.|jak lingko|explorer|bea cukai|joglo lurah|gor |mall$|bus|s61|9e|selamat|ruang iklan|jam gede)",re.I)
# the kind of place by a word in its name, first match first; the empty word is what the category of the map data says
KINDS=[(re.compile(p,re.I),n) for p,n in [(r'masjid|musala|mushol|musola|majlis|\bmt\b','Masjid'),(r'gereja|\bgki\b|\bgpib\b|\bgbi\b|\bgmii\b|hkbp|church','Gereja'),(r'klenteng|dhamma','Klenteng'),(r'yayasan','Yayasan'),(r'm[ou]seum','Museum'),
 (r'\b(?:paud|tkq?|kb|preschool|pre school)\b|day ?care','TK'),(r'\bsd[ni]?\b|ibtidaiyah|\bmi\b','SD'),(r'\bsmpn?\b','SMP'),(r'\bsman?\b|\bsmk\b|^man \d','SMA'),(r'universitas|fakultas|kampus|college|seminary','Kampus'),(r'sekolah|school|academy|\bslb\b|\bskh\b|\bra\b|madrasah|\bmts\b','Sekolah'),
 (r'\bdent|dental|\bgigi\b|\bdrg','Dokter Gigi'),(r'rumah bersalin|\brs\b|rsab|rumah sakit|hospital|siloam|bethsaida|emc health','Rumah Sakit'),(r'klinik|clinic|dermat|skin(?:care)?\b','Klinik'),(r'apotek|apotik|pharma|farma|k-24','Apotek'),(r'optik|optic','Optik'),(r'\bvet|satwa|animal|\bpet\b','Klinik Hewan'),
 (r'warteg','Warteg'),(r'warmindo|indomie','Warmindo'),(r'warkop','Warkop'),(r'martabak','Martabak'),(r'bakso|baso|bakwan malang','Bakso'),(r'\bsoto\b','Soto'),(r'\bsate\b','Sate'),(r'padang|minang|kapau','Rumah Makan Padang'),(r'nasi|sego|nasgor','Nasi Goreng'),(r'\bmie\b|bakmi|kwetiau|cwie','Bakmi'),(r'bubur','Bubur Ayam'),
 (r'bebek','Bebek Goreng'),(r'ayam|geprek|chicken','Ayam Goreng'),(r'sea ?food|sari laut|ikan bakar','Seafood'),(r'pempek','Pempek'),(r'gudeg','Gudeg'),(r'ramen','Ramen'),(r'sushi','Sushi'),(r'steak|grill|bbq|ribs','Steak'),(r'dimsum|dim sum','Dimsum'),(r'pizza','Pizza'),(r'kebab|shawarma','Kebab'),(r'gelato|ice cream|dessert','Es Krim'),(r'\bes\b|juice|\bthai tea|\btea\b|sop duren','Es Teh'),
 (r'roti|bakery|cake|kue\b|brownies|patisserie|pastry|donut|doughnut','Roti'),(r'kopi|coffee|coffe\b|caf[eé]|kopitiam|espresso|kofie','Kopi'),(r'warung|waroeng|waroenk|warunk|kedai|depot','Warung'),(r'rumah makan|\brm\b|resto|kitchen|dapur|dapoer|kantin|bistro|eatery|kuliner|culinary','Rumah Makan'),
 (r'barber|cukur','Barbershop'),(r'salon|hair|nail|beauty|lash|kecantikan|rumah cantik','Salon'),(r'laundry|laundrette','Laundry'),(r'massage|pijat|reflexology|\bspa\b','Pijat'),(r'gym|fitness','Gym'),(r'futsal|padel|billiard|tennis','Futsal'),
 (r'car ?wash|cars wash|cuci','Cuci Mobil'),(r'\bban\b','Ban'),(r'bengkel|garage|garasi|motorsport|b-quik|shop and drive|detailing|autosound|coating|velg|automotive|jok\b','Bengkel'),(r'motor|scooter|moto\b|bike','Motor'),(r'mobil|\bauto|\bcar\b','Mobil'),(r'sepeda','Sepeda'),
 (r'fotocopy|print|sablon|percetakan|sticker|stiker|snapy|foto','Fotokopi'),(r'cell\b|cellular|celllular|ponsel|counter hp|iphone|gadget|pstore|erafone|ibox|oppo','Pulsa'),(r'elektronik|electronic|electrolux|electronica','Elektronik'),(r'komputer|computer','Komputer'),
 (r'emas|jewel','Toko Emas'),(r'bangunan|baut|keramik|perkakas|plafon|pvc','Toko Bangunan'),(r'furniture|springbed|interior','Toko Mebel'),(r'busana|baju|fashion|jeans|hijab|boutique|tailor|clothing|kaos|sepatu','Toko Baju'),(r'beras|sembako|sayur|buah|daging|supermarket|swalayan|toserba|fresh','Toserba'),
 (r'gadai','Gadai'),(r'\bbank\b|\bbjb\b|\bbsi\b|kospin','Bank'),(r'tour|travel','Travel'),(r'kost?\b|kos\b|koolkost','Kost'),(r'hotel|reddoorz|roomme|inn\b','Hotel'),(r'apartemen|apartment|residence|suites|springwood','Apartemen'),(r'\bmall\b|plaza','Plaza'),(r'tower|menara','Tower'),
 (r'\bpt\b|\bpt\.|gedung|graha|wisma|office|building|kantor|kav ','Gedung'),(r'\bruko\b|\brukan\b|shophouse','Ruko'),(r'toko|shop\b|store\b|\btb\b','Toko')]]
CATEGORY=dict(restaurant='Rumah Makan',casual_eatery='Warung',fast_food_restaurant='Rumah Makan',food_court='Rumah Makan',food_and_beverage_store='Toko',coffee_shop='Kopi',cafe='Kopi',bar='Kafe',automotive_service='Bengkel',vehicle_service='Bengkel',vehicle_parts_store='Bengkel',auto_dealer='Mobil',vehicle_dealer='Motor',
 personal_or_beauty_service='Salon',wellness_service='Salon',hardware_home_and_garden_store='Toko Bangunan',fashion_and_apparel_store='Toko Baju',electronics_store='Elektronik',convenience_store='Toserba',department_store='Toserba',bank_or_credit_union='Bank',atm='ATM',financial_service='Kantor',hospital='Klinik',outpatient_care_facility='Klinik',
 dental_clinic='Dokter Gigi',hotel='Hotel',lodging='Kost',place_of_learning='Kursus',specialty_school='Kursus',education='Sekolah',college_university='Kampus',elementary_school='SD',middle_school='SMP',high_school='SMA',preschool='TK',muslim_place_of_worship='Masjid',christian_place_of_worship='Gereja',religious_organization='Yayasan',place_of_worship='Yayasan',
 printing_service='Fotokopi',shopping_mall='Plaza',laundry_service='Laundry',pharmacy_and_drug_store='Apotek',gym='Gym',sporting_goods_store='Toko Olahraga',travel_service='Travel',animal_or_pet_service='Klinik Hewan',stadium_arena='Futsal',shopping='Toko',specialty_store='Toko',fueling_station='SPBU',gas_station='SPBU')
# names written by hand in the builders, with what they show
BY_HAND={'pusdiklat pln & pgn':'Pusdiklat PLM & PGM','toto':'Tota','pulau sentosa':'Pulau Sentusa','springwood residence':'Apartemen Springwud','king koil':'King Kuil','the agathon':'The Agaton','rs sari asih':'RS Sari Asi','emc healthcare':'emk helter','rs emc alam sutera':'RS EMK Alam Sutra','bethsaida hospital':'Betsaida Hospital','brooklyn':'Bruklin','alexandria':'Aleksandra','silk town alexandria':'Aleksandra','permata eksekutif':'Permata Eksekutip','graha pena':'Graha Penna','transmart':'Transmar','tk sd smp islam al hasanah':'TK SD SMP Islam',
 'apartemen springwood':'Apartemen Springwud','springwood.apartemen':'Apartemen Springwud','pasar modern paramount':'Pasar Modern Paramon','heaven (d/h dharmais)':'Rumah Duka','cbd ciledug':'CBC Ciledug','jakarta design center':'Gedung','jakarta eye center':'Klinik','jakarta international tower':'Tower','jakarta premium outlets building':'Plaza','ti-lite':'Toko','dan+dan':'Toserba','buka botol bsd':'Toko','bali house serpong':'Rumah Makan','toko mas laris jaya':'Toko Emas','abadi bird':'Toko Burung','burger bsd maxley':'Burger','citra garden serpong':'Perumahan','ugd  emergency':'UGD','academy of pastry':'Kursus','ji-one motoshop':'Motor',
 **{n:'Rumah Makan' for n in 'bandar djakarta|holy smokes|ikkudo ichi|la glasshouse|lamian palace|mao mala|nanny\'s pavillon|pappajack|papuarocks|pho 24|seorae|she la vie|sutan mangkuto|tekko|the grand ni hao|sarang oci|betawi kitchen|balboni|stevan meat shop'.split('|')}}
# signs written by hand in the builders, which are not in the map data: they go by the words in the name too
SIGNS=set('''aa clothing|abadi bird|academy of pastry|bakso malang mbah ijo|balboni|betawi kitchen|burger bsd maxley|cutt & grill|dapur sanjaya|gs the fresh|italian gelato|ji-one motoshop|kimmy happy cafe|kopi buatan orang rumah|kopi melantjong
eastern kopi tm|kwetiau 28 aho|martabak raja|mira kantin|nanyang kopitiam|nasgor bang kumis|pisa kafe|proking motor|ratna ribs|rumah buah|smp & sma yadika 5 joglo|stevan meat shop|sumber jaya motor|sushi tei|warteg bahari|warkop babay|warung doel
kalijodocoffee_serpong|citra garden serpong|joglo city|ugd  emergency'''.replace('\n','|').split('|'))
LABELS={n.lower() for _,n in KINDS}|{n.lower() for n in CATEGORY.values()}|{n.lower() for n in BY_HAND.values()}|{'golf club','sport club','toilet','musala','roti','kopi','minimarket','informasi','loket','gedung','broadway','the flavor bliss','flavor bliss'}
AREAS={'alam sutera','alam sutra','palmerah barat','bazoka raya','joglo','joglo raya','ciledug','graha raya','gading serpong','pos pengumben','kebon jeruk','karang tengah','meruya','bsd','bsd city','slipi','senayan','pesanggrahan',
 'jatake','cicayur','cisauk','serpong','rawa buntu','sudimara','jurangmangu','pondok ranji','kebayoran','kebayoran lama','palmerah','tanah abang','olivia','renata','onyx','prominence','escala 1','escala 2','sutera utama','sports center','il lago',}
# names that this file has put in before
NEW={n.lower() for _,n in CHAINS if n!='Bank'}
DONE=re.compile(r'(?<![a-z])(?:%s)(?![a-z])'%'|'.join(sorted({re.escape(n) for _,n in WORDS},key=len,reverse=True)),re.I)
@functools.lru_cache(None)
def known():
    """Every name in the map data, in small letters, with its category."""
    o={}
    for f in glob.glob(HERE+'/data/*buildings.parquet')+[HERE+'/data/building.parquet']:
        import pyarrow.parquet as pq
        t=pq.read_table(f,columns=[c for c in pq.read_schema(f).names if c in('name','names','place','class')]).to_pylist()
        for r in t:
            for n in(r.get('name'),r.get('place'),(r.get('names') or {}).get('primary') if isinstance(r.get('names'),dict) else r.get('names')):
                if n and isinstance(n,str): o[n.lower()]={'house':'','apartments':'lodging','hotel':'hotel','hospital':'hospital','school':'education','mosque':'muslim_place_of_worship','church':'christian_place_of_worship','retail':'shopping'}.get(r.get('class') or '','building')
    for p in json.load(open(HERE+'/data/places.json',encoding='utf-8')): o[p[0].lower()]=p[4]
    return o
def same(new,old): return new.upper() if old.isupper() and len(old)>3 else new
@functools.lru_cache(None)
def rename(t):
    low=t.strip().lower()
    if low in LABELS or low in AREAS or low in NEW or DONE.search(t) or re.match(r'BINA(?:$| (?:University|UNIVERSITY|Alam|Anggrek|Syahdan|Center|Kemanggisan)\b)',t): return t
    if low in BY_HAND: return same(BY_HAND[low],t)
    if BINUS.match(low): return BINUS.sub('BINA',t)
    if re.match(r'(?:jalan|jl|gang|kali\b|sbr\. sd)',low): return t
    for p,n in CHAINS:
        if p.search(t): return same(n,t) if n!='bipi' else n
    s=t
    for p,n in WORDS: s=p.sub(lambda m:same(n,m[0]),s)
    if s!=t: return BINUS.sub('BINA',s)
    if KEEP.match(low): return t
    cat=known().get(low)
    if cat is None and low not in SIGNS: return t
    for p,n in KINDS:
        if p.search(t): return same(n,t)
    return same(CATEGORY.get(cat,'Gedung' if cat=='building' else 'Toko'),t)
def words(t):
    """For names of rides and stops: only the brands inside the text."""
    for p,n in WORDS: t=p.sub(lambda m:same(n,m[0]),t)
    t=BINUS.sub('BINA',t)
    return 'IKIA' if t=='IKEA' else t
ESC=lambda s:s.replace('&','&amp;').replace('<','&lt;').replace('>','&gt;')
def apply(xml):
    """The text of a place file with the names changed on signs, labels, rides and stops."""
    r=lambda m:m[1]+ESC(rename(html.unescape(m[2])))+m[3]
    xml=re.sub(r'(<string name="Text">)([^<]*)(</string>)',r,xml)
    xml=re.sub(r'(?m)^(S [^|\n]{5,140}\|)([^\n<]*?)(\]\][^\n]*)?$',lambda m:m[1]+ESC(rename(html.unescape(m[2])))+(m[3] or ''),xml)
    q=lambda f:lambda m:m[1]+ESC(f(html.unescape(m[2]).replace('\\"','"')).replace('"','\\"'))+m[3]
    xml=re.sub(r'(\btext = ")((?:[^"\\\n]|\\.)*)(")',q(rename),xml)
    return re.sub(r'(\b(?:name|Name|finish|Finish|routes|to) = ")((?:[^"\\\n]|\\.)*(?:[Bb][Ii][Nn][Uu][Ss]|Summarecon|IKEA|Living World)(?:[^"\\\n]|\\.)*)(")',q(words),xml)
if __name__=='__main__':
    import sys
    t=open(sys.argv[1],encoding='utf-8').read();o=set()
    for m in re.finditer(r'<string name="Text">([^<]*)<|(?m:^S [^|\n]{5,140}\|([^\n<\]]*))|\btext = "((?:[^"\\\n]|\\.)*)"',t): o.add(html.unescape(m[1] or m[2] or m[3] or ''))
    for n in sorted(o): print(f'{n!r:50} {rename(n)!r}' if rename(n)!=n else f'{n!r:50} -')
