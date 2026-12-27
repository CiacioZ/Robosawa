// nubi.c - Volo sopra un rilievo di nuvole che si ripete: per ogni pixel, dove il raggio tocca le nuvole.
#include <math.h>
static inline float bil(const float*T,int S,float u,float v){float fu=floorf(u),fv=floorf(v);int a=((int)fu%S+S)%S,b=((int)fv%S+S)%S,a1=(a+1)%S,b1=(b+1)%S;u-=fu;v-=fv;return (T[b*S+a]*(1-u)+T[b*S+a1]*u)*(1-v)+(T[b1*S+a]*(1-u)+T[b1*S+a1]*u)*v;}
void fly(const float*H,const float*L,int S,float hmax,float cam,float focal,float off,int W,int R,float*lit,float*dep){
  for(int r=0;r<R;r++)for(int x=0;x<W;x++){
    float dy=-(r+0.5f)/focal,dx=(x-W*0.5f+0.5f)/focal,z=(hmax-cam)/dy; if(z<8)z=8; float zp=z; int hit=0;
    for(int k=0;k<1400&&z<5200;k++){ float y=cam+dy*z; if(y<0){hit=1;break;} float h=bil(H,S,dx*z,z+off); if(y<=h){hit=1;break;} zp=z; z+=fmaxf(z*0.0035f,(y-h)*0.35f+0.15f); }
    if(hit){float a=zp,b=z;for(int k=0;k<7;k++){float m=(a+b)*0.5f; if(cam+dy*m<=bil(H,S,dx*m,m+off))b=m;else a=m;} z=b;}
    lit[r*W+x]=bil(L,S,dx*z,z+off); dep[r*W+x]=z; }
}
