"""Shared by the scripts that fetch data near the rides."""
import os,json,math,shapely
HERE=os.path.dirname(os.path.abspath(__file__));ROUTE=HERE+'/../../route.json';R=json.load(open(ROUTE,encoding='utf-8'));O=R['origin_lonlat'];K=111320;CX=math.cos(math.radians(6.22))
def lines(kinds=('roads','oncoming')):
    """Every road of the main ride, the shortcuts and the extra rides, in route.json metres."""
    return [shapely.LineString(d['points']) for s in R['sections']+R.get('shortcuts',[])+R.get('rides',[]) for k in kinds for d in s.get(k,[]) if len(d['points'])>1]
def areas():
    """The neighbourhoods that are built whole, with every street, in route.json metres."""
    return [shapely.Polygon(a['outline']) for a in R.get('areas',[])]
