// sdf.c - Motore dei modelli: disegna solidi (SDF) in proiezione parallela e restituisce, per
// ogni campione, normale, profondità, punto locale, pezzo colpito, occlusione e ombra.
#include <math.h>
#include <stdlib.h>
#define NF 32
typedef struct {float x,y,z;} v3;
static inline float mn(float a,float b){return a<b?a:b;} static inline float mx(float a,float b){return a>b?a:b;}
static inline float cl(float x,float a,float b){return x<a?a:(x>b?b:x);}
static inline v3 loc(const float*p,v3 q){const float*m=p+12;v3 r={m[0]*q.x+m[1]*q.y+m[2]*q.z+m[3],m[4]*q.x+m[5]*q.y+m[6]*q.z+m[7],m[8]*q.x+m[9]*q.y+m[10]*q.z+m[11]};return r;}
static float prim(const float*p,v3 w){
  v3 q=loc(p,w); float a=p[5],b=p[6],c=p[7],d=p[8],e=p[9],f=p[10];
  switch((int)p[0]){
  case 0:{ // ellissoide
    float k0=sqrtf(q.x*q.x/(a*a)+q.y*q.y/(b*b)+q.z*q.z/(c*c));
    float k1=sqrtf(q.x*q.x/(a*a*a*a)+q.y*q.y/(b*b*b*b)+q.z*q.z/(c*c*c*c));
    if(k0<1e-4f) return -mn(a,mn(b,c)); return k0*(k0-1.0f)/k1;}
  case 1:{ // scatola arrotondata, rastremata verso l'alto (e su x, f su z)
    float t=cl((q.y+b)/(2*b),0,1); float sx=1+(e-1)*t, sz=1+(f-1)*t; float s=mn(1,mn(sx,sz));
    float x=fabsf(q.x)/sx-(a-d),y=fabsf(q.y)-(b-d),z=fabsf(q.z)/sz-(c-d);
    float ox=mx(x,0),oy=mx(y,0),oz=mx(z,0);
    float len=sqrtf(ox*ox+oy*oy+oz*oz)+mn(mx(x,mx(y,z)),0)-d; return len*s*0.9f;}
  case 2:{ // cono tondo da (0,0,0) raggio a, a (0,c,0) raggio b
    float r=sqrtf(q.x*q.x+q.z*q.z),y=q.y; float bb=(a-b)/c; bb=cl(bb,-0.99f,0.99f); float aa=sqrtf(1-bb*bb);
    float k=-bb*r+aa*y; if(k<0) return sqrtf(r*r+y*y)-a; if(k>aa*c) return sqrtf(r*r+(y-c)*(y-c))-b; return r*aa+y*bb-a;}
  case 3:{ // cilindro su y: raggio a, mezza altezza b, bordo c
    float r=sqrtf(q.x*q.x+q.z*q.z)-(a-c),y=fabsf(q.y)-(b-c); float ox=mx(r,0),oy=mx(y,0);
    return sqrtf(ox*ox+oy*oy)+mn(mx(r,y),0)-c;}
  case 4:{ float r=sqrtf(q.x*q.x+q.z*q.z)-a; return sqrtf(r*r+q.y*q.y)-b; } // toro
  case 5:{ // cono troncato raggio a (basso) b (alto), mezza altezza c, bordo d
    float r=sqrtf(q.x*q.x+q.z*q.z); float k2x=b-a,k2y=2*c; float cax=r-mn(r,q.y<0?a:b),cay=fabsf(q.y)-c;
    float t=cl(((b-r)*k2x+(c-q.y)*k2y)/(k2x*k2x+k2y*k2y),0,1); float cbx=r-b+k2x*t,cby=q.y-c+k2y*t;
    float s=(cbx<0&&cay<0)?-1:1; return s*sqrtf(mn(cax*cax+cay*cay,cbx*cbx+cby*cby))-d;}
  case 6:{ // lama: ellissoide schiacciata che si assottiglia verso l'alto (membrane, pinne)
    float t=cl(q.y/b,0,1); float s=1-t*(1-d); float x=fabsf(q.x)/s-a, y=fabsf(q.y-b*0.5f)-b*0.5f, z=fabsf(q.z)-c;
    float ox=mx(x,0),oy=mx(y,0),oz=mx(z,0); return (sqrtf(ox*ox+oy*oy+oz*oz)+mn(mx(x,mx(y,z)),0))*mx(d,0.35f)*0.9f;}
  } return 1e9f;}
typedef struct {int a,b; v3 c; float r;} grp;
static float map(const float*P,const grp*G,int ng,v3 w,int*hit){
  float best=1e9f; int bi=-1;
  for(int g=0;g<ng;g++){
    float dx=w.x-G[g].c.x,dy=w.y-G[g].c.y,dz=w.z-G[g].c.z; float lb=sqrtf(dx*dx+dy*dy+dz*dz)-G[g].r;
    if(lb>best) continue;
    float d=1e9f; int id=-1; float idd=1e9f;
    for(int i=G[g].a;i<G[g].b;i++){ const float*p=P+i*NF; float e=prim(p,w); float k=p[2]; int op=(int)p[1];
      if(op==0){ if(e<idd){idd=e;id=i;} if(k>0&&d<1e8f){float h=mx(k-fabsf(d-e),0)/k; d=mn(d,e)-h*h*k*0.25f;} else d=mn(d,e);}
      else if(op==1){ if(-e>d){ id=i; idd=-e;} if(k>0){float h=mx(k-fabsf(d+e),0)/k; d=mx(d,-e)+h*h*k*0.25f;} else d=mx(d,-e);}
      else { d=mx(d,e);} }
    if(d<best){best=d;bi=id;} }
  if(hit)*hit=bi; return best;}
// cam: matrice 3x3 (righe: destra, alto, verso l'osservatore); (cx,cy) angolo in basso a sinistra, step = lato di un campione
void render(const float*P,int np,const float*cam,float cx,float cy,float step,int W,int H,const float*L,
  float*nor,float*dep,float*lp,int*pid,float*ao,float*sh){
  grp*G=malloc(sizeof(grp)*(np+1)); int ng=0;
  for(int i=0;i<np;){int g=(int)P[i*NF+4],j=i; while(j<np&&(int)P[j*NF+4]==g)j++;
    v3 c={0,0,0}; int n=0; for(int k=i;k<j;k++) if((int)P[k*NF+1]==0){c.x+=P[k*NF+25];c.y+=P[k*NF+26];c.z+=P[k*NF+27];n++;}
    if(n){c.x/=n;c.y/=n;c.z/=n;} float r=0; for(int k=i;k<j;k++) if((int)P[k*NF+1]==0){float dx=P[k*NF+25]-c.x,dy=P[k*NF+26]-c.y,dz=P[k*NF+27]-c.z; r=mx(r,sqrtf(dx*dx+dy*dy+dz*dz)+P[k*NF+24]+P[k*NF+2]);}
    G[ng].a=i;G[ng].b=j;G[ng].c=c;G[ng].r=r;ng++;i=j;}
  v3 R={cam[0],cam[1],cam[2]},U={cam[3],cam[4],cam[5]},F={cam[6],cam[7],cam[8]}; const float FAR=260;
  #pragma omp parallel for schedule(dynamic,4)
  for(int y=0;y<H;y++) for(int x=0;x<W;x++){ int o=y*W+x; float sx=cx+(x+0.5f)*step, sy=cy+(H-1-y+0.5f)*step;
    v3 ro={R.x*sx+U.x*sy+F.x*FAR/2,R.y*sx+U.y*sy+F.y*FAR/2,R.z*sx+U.z*sy+F.z*FAR/2}; float t=0; int hit=-1; pid[o]=-1; dep[o]=1e9f;
    for(int i=0;i<140;i++){ v3 p={ro.x-F.x*t,ro.y-F.y*t,ro.z-F.z*t}; float d=map(P,G,ng,p,&hit); if(d<0.03f){pid[o]=hit;break;} t+=d*0.85f; if(t>FAR)break;}
    if(pid[o]<0) continue; dep[o]=t; v3 p={ro.x-F.x*t,ro.y-F.y*t,ro.z-F.z*t}; const float e=0.12f; float n1,n2,n3,n4;
    {v3 q={p.x+e,p.y-e,p.z-e};n1=map(P,G,ng,q,0);}{v3 q={p.x-e,p.y-e,p.z+e};n2=map(P,G,ng,q,0);}{v3 q={p.x-e,p.y+e,p.z-e};n3=map(P,G,ng,q,0);}{v3 q={p.x+e,p.y+e,p.z+e};n4=map(P,G,ng,q,0);}
    v3 n={n1-n2-n3+n4,-n1-n2+n3+n4,-n1+n2-n3+n4}; float l=sqrtf(n.x*n.x+n.y*n.y+n.z*n.z)+1e-9f; n.x/=l;n.y/=l;n.z/=l;
    nor[3*o]=n.x*R.x+n.y*R.y+n.z*R.z; nor[3*o+1]=n.x*U.x+n.y*U.y+n.z*U.z; nor[3*o+2]=n.x*F.x+n.y*F.y+n.z*F.z;
    v3 q=loc(P+pid[o]*NF,p); lp[3*o]=q.x;lp[3*o+1]=q.y;lp[3*o+2]=q.z;
    float a=0,w=1; for(int i=1;i<=5;i++){float h=0.6f*i*i*0.55f; v3 s={p.x+n.x*h,p.y+n.y*h,p.z+n.z*h}; a+=w*(h-map(P,G,ng,s,0))/h; w*=0.8f;} ao[o]=cl(1-a/3.36f,0,1);
    float s=1,tt=1.2f; v3 ld={L[0]*R.x+L[1]*U.x+L[2]*F.x,L[0]*R.y+L[1]*U.y+L[2]*F.y,L[0]*R.z+L[1]*U.z+L[2]*F.z};
    for(int i=0;i<40&&tt<90;i++){ v3 b={p.x+n.x*0.4f+ld.x*tt,p.y+n.y*0.4f+ld.y*tt,p.z+n.z*0.4f+ld.z*tt}; float h=map(P,G,ng,b,0); if(h<0.02f){s=0;break;} s=mn(s,7*h/tt); tt+=mx(h,0.5f);} sh[o]=cl(s,0,1);
  } free(G);}
