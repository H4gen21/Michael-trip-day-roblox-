"""Real brand names that players must not see, and what the game shows instead. The map data keeps the real names, because the
builders look places up by them; the names change when a place file is written (all builders and refresh_scripts.py).
To rename one more brand, add it to RENAMED and run refresh_scripts.py on the finished maps."""
import re
RENAMED={'Pertamina':'Pertamuani','Burger King':'Burger'}
FIND=re.compile(r'(?<![A-Za-z])(%s)(?![A-Za-z])'%'|'.join(re.escape(k).replace(r'\ ',r'[\s_-]?') for k in sorted(RENAMED,key=len,reverse=True)),re.I)
KEY=lambda t:re.sub(r'[\s_-]','',t).lower()
NEW={KEY(k):v for k,v in RENAMED.items()}
def rename(text):
    """The text with every renamed brand replaced, capitals kept: PERTAMINA becomes PERTAMUANI."""
    def new(m): t=NEW[KEY(m[0])];return t.upper() if m[0].isupper() else t.lower() if m[0].islower() else t
    return FIND.sub(new,text)
