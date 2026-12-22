import sys,time,pyarrow.parquet as pq,pyarrow.dataset as ds,pyarrow.fs as fs,pyarrow.compute as pc,pyarrow as pa
from concurrent.futures import ThreadPoolExecutor
import os
W,S,E,N=106.60,-6.335,106.82,-6.16
def mk():
    p=os.environ.get('HTTPS_PROXY')
    return fs.S3FileSystem(anonymous=True,region='us-west-2',**({'proxy_options':p} if p else {}))
f=mk()
th,ty=sys.argv[1:3]
base=f'overturemaps-us-west-2/release/2026-12-16.0/theme={th}/type={ty}/'
files=[x.path for x in f.get_file_info(fs.FileSelector(base)) if x.size]
print(len(files),'files',flush=True)
def one(p):
    for a in range(4):
        try:
            pf=pq.ParquetFile(f.open_input_file(p));m=pf.metadata
            names=[m.schema.column(i).path for i in range(m.num_columns)]
            ix={k:names.index('bbox.'+k) for k in('xmin','xmax','ymin','ymax')}
            rg=[]
            for i in range(m.num_row_groups):
                s={k:m.row_group(i).column(j).statistics for k,j in ix.items()}
                if s['xmin'].min<=E and s['xmax'].max>=W and s['ymin'].min<=N and s['ymax'].max>=S: rg.append(i)
            if not rg:return None
            t=pf.read_row_groups(rg);b=t['bbox'].combine_chunks()
            g=lambda k:pc.struct_field(b,k)
            mask=pc.and_(pc.and_(pc.less_equal(g('xmin'),E),pc.greater_equal(g('xmax'),W)),pc.and_(pc.less_equal(g('ymin'),N),pc.greater_equal(g('ymax'),S)))
            return t.filter(mask)
        except Exception as e:
            err=e;time.sleep(1)
    raise err
with ThreadPoolExecutor(12) as x: r=[t for t in x.map(one,files) if t is not None and t.num_rows]
t=pa.concat_tables(r,promote_options='default');print(ty,t.num_rows);pq.write_table(t,f'/tmp/data/{ty}.parquet')
