#include "Light.h"
#include <cmath>
#include <vector>
#include <algorithm>
using namespace std;
namespace {
constexpr float tau=6.28318530718f;
struct V {
    float x,y,z;
    V operator+(V b) const {return {x+b.x,y+b.y,z+b.z};}
    V operator*(float s) const {return {x*s,y*s,z*s};}
    V& operator+=(V b){return *this=*this+b;}
};
V mix(V a,V b,float f){return a*(1-f)+b*f;}
float random01(uint32_t &s){s^=s<<13;s^=s>>17;s^=s<<5;return (s>>8)/16777216.f;}
const V pigments[][4]={
    {{.12,.035,.83},{.045,.72,1},{1,.12,.38},{1,.56,.16}},
    {{.03,.18,1},{.05,1,.83},{.38,.42,1},{.93,.79,1}},
    {{.78,.018,.065},{1,.19,.018},{1,.63,.12},{1,.88,.54}},
    {{.12,.014,.56},{.65,.08,1},{1,.16,.58},{1,.64,.68}},
    {{.006,.23,.26},{.04,.77,.45},{.66,1,.49},{1,.73,.19}},
    {{.09,.13,.24},{.36,.48,.67},{.91,.94,1},{1,.68,.34}}
};
V dye(int p,float t){
    float k=1.499f+1.499f*sinf(t);
    int i=int(k);
    V c=mix(pigments[p][i],pigments[p][i+1],k-i); return {c.x*c.x,c.y*c.y,c.z*c.z};
}
void blur(vector<V>&a,vector<V>&b,int w,int h,int r){
    for(int y=0;y<h;y++){
        V s={};
        for(int x=-r;x<w;x++){
            if(x+r<w)s+=a[y*w+x+r];
            if(x>r)s+=a[y*w+x-r-1]*(-1);
            if(x>=0)b[y*w+x]=s*(1.f/(2*r+1));
        }
    }
    for(int x=0;x<w;x++){
        V s={};
        for(int y=-r;y<h;y++){
            if(y+r<h)s+=b[(y+r)*w+x];
            if(y>r)s+=b[(y-r-1)*w+x]*(-1);
            if(y>=0)a[y*w+x]=s*(1.f/(2*r+1));
        }
    }
}
}
void weave(uint8_t *pixels,int w,int h,int form,int palette,float t,float yaw,float tilt,
           float scale,float fold,float twist,float light,float shift,int seed,int quality){
    if(!pixels || w<16 || h<16 || palette<0 || palette>5)return;
    vector<V> buf(w*h);
    uint32_t rng=uint32_t(seed)+81273;
    float ph=random01(rng)*tau, unit=min(w,h)*.39f*scale;
    float cy=cosf(yaw+.12f*sinf(t)),sy=sinf(yaw+.12f*sinf(t)),cx=cosf(tilt),sx=sinf(tilt);
    auto dot=[&](float x,float y,V c){
        if(!(x>=0&&x<w-1&&y>=0&&y<h-1))return;
        int i=int(y)*w+int(x);
        float a=x-int(x),b=y-int(y);
        buf[i]+=c*((1-a)*(1-b));buf[i+1]+=c*(a*(1-b));
        buf[i+w]+=c*((1-a)*b);buf[i+w+1]+=c*(a*b);
    };
    int strands=quality>0?480:(quality<0?128:232), steps=quality>0?1120:(quality<0?300:520);
    for(int j=0;j<strands;j++){
        float v=float(j)/strands, b=v*2-1, wave=t+ph, k=twist*2-1;
        float glint=random01(rng), jitter=random01(rng);
        float power=(.075f+glint*glint*glint*2.35f)*(j%31==0?3.f:1.f);
        float angle=v*2.9f+ph+.22f*sinf(t);
        float px=0,py=0;
        for(int i=0;i<=steps;i++){
            float a=tau*i/steps, x,y,z, r, u, m, q;
            float pulse=fold+.075f*sinf(wave), d=b*(.52f+.26f*k);
            switch(form){
            case 0: // folded peony
                u=a+b*(.32f+k*.34f)+.07f*sinf(wave+3*a);
                m=5*a+1.6f*b+.38f*sinf(wave);
                r=.62f+.28f*b+(.08f+.23f*pulse)*cosf(m)+.075f*sinf(3*a+wave+b);
                z=.32f*sinf(m+.8f)+.26f*cosf(2*a+wave+b)+d*.32f;
                x=r*cosf(u);y=r*sinf(u);break;
            case 1: // torus knot
                u=3*a+wave+.9f*b;
                r=.69f+(.21f+pulse*.23f)*cosf(u)+.13f*b;
                x=r*cosf(2*a+k*b);y=r*sinf(2*a+k*b);z=.47f*sinf(u)+d*.53f;break;
            case 2: // aurora
                u=a+b*.56f;
                x=1.04f*cosf(u);
                y=.43f*sinf(2*a+wave+b*k)+d*.94f+.23f*pulse*cosf(5*a+b*2);
                z=.68f*sinf(u)+.24f*cosf(3*a+b+wave);break;
            case 3: // nautilus
                u=2*a+wave+b*.44f;
                q=a*(1+2*pulse)+wave+k*b;
                r=.58f+.35f*cosf(3*a+b*2)+.12f*b;
                x=r*cosf(u);y=r*sinf(u);z=.52f*sinf(3*a+b*2)+.22f*cosf(q)*sinf(a);break;
            case 4: // lattice sphere
                u=v*tau+.35f*sinf(3*a+wave)+k*sinf(2*a);
                r=.82f+.26f*pulse*cosf(6*u+wave)*sinf(3*a);
                x=r*cosf(a)*cosf(u);y=r*sinf(a);z=r*cosf(a)*sinf(u);break;
            default: // butterfly
                u=a+d*.44f;
                r=.58f+.35f*cosf(2*a)+.12f*sinf(5*a+wave+2*b)+.15f*b;
                x=r*cosf(u);y=.78f*sinf(2*u+k*b)+.17f*b;z=.66f*pulse*cosf(4*a+wave+b);break;
            }
            float X=x*cy+z*sy,Z=z*cy-x*sy,Y=y*cx-Z*sx;
            Z=Z*cx+y*sx;
            float f=unit/(1-.20f*Z);
            float dx=w*.5f+X*f,dy=h*.5f+Y*f;
            if(i>0){
                float len=max(abs(dx-px),abs(dy-py));
                int n=min(100,int(len)+1);
                float spec=.51f+.49f*cosf(a*3+angle+wave+Z*2);
                float alpha=light*power*(.14f+spec*spec)*(.88f+Z*.54f);
                V c=dye(palette,a+angle*.67f+Z*.77f+(shift-.5f)*tau)* (alpha*(135.f/strands)*(len+.08f)/n*max(.65f,unit/305.f));
                for(int l=0;l<n;l++)dot(px+(dx-px)*l/n,py+(dy-py)*l/n,c);
                if((i+j*71)%157==0 && jitter>.35f){
                    dot(dx,dy,c*32); if(jitter>.91f){ for(int l=1;l<=unit*.042f;l++){V sun=c*(3.f/l);dot(dx+l,dy,sun);dot(dx-l,dy,sun);dot(dx,dy+l,sun);dot(dx,dy-l,sun);} }
                }
            }
            px=dx;py=dy;
        }
    }
    for(int i=0;i<1650;i++){
        float x=random01(rng)*w,y=random01(rng)*h,g=random01(rng),s=random01(rng);
        float rad=unit*.0025f*g*g*g;
        V c=dye(palette,s*tau)*((.35f+.32f*sinf(t+12*g))*g*g*g*g*light);
        x+=unit*.024f*cosf(t+s*8);y+=unit*.024f*sinf(t+g*9);
        dot(x,y,c);
        if(g>.92f)for(int l=1;l<rad*4+1;l++){
            V v=c*(.3f/l);dot(x+l,y,v);dot(x-l,y,v);dot(x,y+l,v);dot(x,y-l,v);
        }
    }
    int W=(w+5)/6,H=(h+5)/6;
    vector<V> glow(W*H),temp(W*H);
    for(int y=0;y<h;y++)for(int x=0;x<w;x++)glow[y/6*W+x/6]+=buf[y*w+x]*(1.f/36);
    blur(glow,temp,W,H,max(1,W/42));blur(glow,temp,W,H,max(1,W/50));
    V fog=pigments[palette][0];
    auto tone=[](float a){return uint8_t(255.f*min(1.f,max(0.f,a)));};
    for(int y=0;y<h;y++)for(int x=0;x<w;x++){
        float u=float(x-w/2)/w,v=float(y-h/2)/w,fade=1/(1+5*(u*u+v*v));
        int ix=min(x/6,W-2),iy=min(y/6,H-2),g=iy*W+ix;
        float fx=(x%6)/6.f,fy=(y%6)/6.f;
        V halo=mix(mix(glow[g],glow[g+1],fx),mix(glow[g+W],glow[g+W+1],fx),fy);
        V pigment=buf[y*w+x]+halo*.26f;
        float hi=max(.0001f,max(pigment.x,max(pigment.y,pigment.z)));
        float lo=max(0.f,min(pigment.x,min(pigment.y,pigment.z)));
        V paper=mix({.975f,.979f,1.f},mix({.835f,.86f,.97f},fog,.12f),.6f*fade*fade);
        float ink=1.f-1.f/(1.f+hi*4.4f);
        V pure=(pigment+V{-lo,-lo,-lo}*.86f)*(1.f/hi);
        V color=pure*.92f+V{.04f,.016f,.12f};
        V c=mix(paper,color,ink);
        c=mix(c,{1,1,1},.88f*hi/(hi+6.f));
        int idx=(y*w+x)*4;
        pixels[idx]=tone(c.z);pixels[idx+1]=tone(c.y);pixels[idx+2]=tone(c.x);pixels[idx+3]=255;
    }
}

