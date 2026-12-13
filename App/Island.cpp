#include "Light.h"
#include <vector>
#include <cmath>
#include <algorithm>

namespace {
using namespace std;
// Orthographic scene. Each frame owns its geometry, depth and shadow buffers.
constexpr float pi=3.14159265f;
struct P {
    float x,y,z;
    P operator+(P b) const {return {x+b.x,y+b.y,z+b.z};}
    P operator-(P b) const {return {x-b.x,y-b.y,z-b.z};}
    P operator*(float a) const {return {x*a,y*a,z*a};}
    float dot(P a) const {return x*a.x+y*a.y+z*a.z;}
    P cross(P a) const {return {y*a.z-z*a.y,z*a.x-x*a.z,x*a.y-y*a.x};}
    P norm()const{return *this*(1.f/sqrtf(dot(*this)+1e-10f));}
};
P rgb(int c){return {float(c>>16&255),float(c>>8&255),float(c&255)};}
P mix(P a,P b,float t){return a*(1-t)+b*t;}
const P Y={0,1,0},X={1,0,0},Z={0,0,1};
const P sun=P{-.52f,1,.47f}.norm();
struct Tri {P a,b,c,col;};
struct Space {
    vector<Tri> tris;
    P anchors[5];
    unsigned seed=4271;
    float rnd(){seed=seed*1664525+1013904223;return (seed>>8)/16777216.f;}
    void tri(P a,P b,P c,P color,bool flat=false){
        P n=(b-a).cross(c-a).norm();
        float key=max(0.f,n.dot(sun)),up=n.y*.5f+.5f;
        P col=color*(.58f+.19f*up+.35f*key)+P{10,11,25}*(1-key);
        tris.push_back({a,b,c,flat?color:col});
    }
    void quad(P a,P b,P c,P d,P col,bool flat=false){
        tri(a,b,c,col,flat);tri(a,c,d,col,flat);
    }
    void slab(P p,P u,P v,P w,P col){
        for(int i=0;i<3;i++){
            P a=p-u-v,b=p+u-v,c=p+u+v,d=p-u+v;
            quad(a+w,b+w,c+w,d+w,col);
            quad(d-w,c-w,b-w,a-w,col);
            P t=u;u=v;v=w;w=t;
        }
    }
    void box(P p,float x,float y,float z,P col){slab(p,X*(x/2),Y*(y/2),Z*(z/2),col);}
    void rod(P a,P b,float r,float q,P col,int n=10){
        P axis=(b-a).norm(), u=axis.cross(abs(axis.y)>.9f?X:Y).norm(),v=axis.cross(u);
        P prev=u;
        for(int j=1;j<=n;j++){
            float f=2*pi*j/n;P d=u*cosf(f)+v*sinf(f);
            quad(a+prev*r,a+d*r,b+d*q,b+prev*q,col);
            if(q>0)tri(b,b+prev*q,b+d*q,col);
            if(r>0)tri(a,a+d*r,a+prev*r,col);
            prev=d;
        }
    }
    void ball(P p,float x,float y,float z,P col,int n=9,bool flat=false){
        int rings=max(4,n/2);
        P prev[33],curr[33];
        for(int k=0;k<=rings;k++){
            float f=pi*k/rings-pi*.5f;
            for(int j=0;j<=n;j++){
                float t=j*2*pi/n;
                curr[j]=p+P{x*cosf(f)*sinf(t),y*sinf(f),z*cosf(f)*cosf(t)};
                if(j&&k)quad(prev[j-1],prev[j],curr[j],curr[j-1],col,flat);
            }
            copy(curr,curr+n+1,prev);
        }
    }
    void orb(P p,float r,P c,int n=8){ball(p,r,r,r,c,n);}
    P grass,leaf,blossom,paint;
    const P ivory=rgb(0xfff1cf), red=rgb(0xf4573e), brown=rgb(0x8a4d35),dark=rgb(0x1b3a57),
        gold=rgb(0xffb527),teal=rgb(0x278c9f),glass=rgb(0x6fecf7);
    void tree(P p,float s,int type){
        rod(p,p+Y*(s*.73f),s*.076f,s*.04f,brown,6);
        P c=(type==2?blossom:leaf)*(.86f+rnd()*.34f);
        if(type==1){
            for(int j=0;j<3;j++)
                rod(p+Y*(s*(.28f+.26f*j)),p+Y*(s*(.95f+.22f*j)),s*(.36f-.06f*j),0,c*(.85f+.13f*j),8);
        }else{
            ball(p+Y*(.86f*s),s*.46f,s*.45f,s*.47f,c);
            for(int j=0;j<4;j++){
                float t=j*pi*.5f;
                orb(p+P{cosf(t)*.34f,.72f+rnd()*.22f,sinf(t)*.34f}*s,s*.27f,c*(.9f+.24f*rnd()));
            }
            if(type==2)for(int k=0;k<11;k++){
                float t=rnd()*pi*2;orb(p+P{.45f*sinf(t),.86f+rnd()*.27f,.45f*cosf(t)}*s,.067f*s,ivory,5);
            }
        }
    }
    void house(P o,float s,float t,P roof,bool shop){
        P u={cosf(t)*s,0,-sinf(t)*s},v=Y*s,w={sinf(t)*s,0,cosf(t)*s};
        auto block=[&](float x,float y,float z,float a,float b,float c,P color){
            slab(o+u*x+v*y+w*z,u*(a/2),v*(b/2),w*(c/2),color);
        };
        block(0,.11f,0,2.16f,.25f,1.72f,brown);
        block(0,.69f,0,2,1.16f,1.56f,ivory);
        for(int sign:{-1,1}){
            float f=sign;
            block(f*.94f,.7f,.78f,.1f,1.15f,.09f,brown);
            P a=o+u*f;
            tri(a+v*1.26f-w*.78f,a+v*1.26f+w*.78f,a+v*1.98f,ivory);
            P slope=v*.76f+w*.96f*f;
            slab(o+v*1.63f-w*(.48f*f),u*1.19f,slope*.53f,(u.cross(slope)).norm()*(s*.066f),roof);
            for(int j=0;j<=12;j++)
                rod(o+u*(-1.18f+.196f*j)+v*1.31f-w*f,o+u*(-1.18f+.196f*j)+v*2.1f,.034f*s,.034f*s,roof*1.06f,5);
            block(1.01f*f,.8f,0,.05f,.55f,.56f,teal);
            block(1.04f*f,.8f,0,.06f,.57f,.055f,ivory);
        }
        block(-.44f,.6f,.81f,.46f,1.0f,.08f,teal);
        block(-.44f,.85f,.86f,.32f,.32f,.05f,glass);
        block(.40f,.73f,.81f,.65f,.62f,.07f,dark);
        for(int j=0;j<4;j++)block(.25f+.3f*(j%2),.59f+.29f*(j/2),.86f,.245f,.245f,.06f,j%2?glass:gold);
        block(.4f,.39f,.9f,.81f,.08f,.2f,brown);
        block(-.44f,.12f,1,.79f,.19f,.48f,ivory);
        block(-.66f,1.99f,-.19f,.31f,.63f,.31f,ivory);
        block(-.66f,2.31f,-.19f,.39f,.13f,.39f,brown);
        if(shop){
            for(int j=0;j<9;j++){
                P a=o+u*(-.94f+j*.235f)+v*1.22f+w*1.015f;
                slab(a,u*.118f,(v+w*.35f)*.04f,(w-v*.35f)*.27f,j%2?ivory:red);
                block(-.94f+j*.235f,1.08f,1.27f,.235f,.14f,.07f,j%2?ivory:red);
            }
        }
    }
    void build(int season,int stage,int garden,int accent,float time){
        tris.reserve(90000);
        int colors[][4]={{0x96d95c,0x319562,0xff9bad,0x138bb0},{0xbadf84,0xe889a5,0xffc2cd,0xb86ab3},
                         {0xf7c263,0xd96927,0xff9434,0xac5640},{0xe1f7ff,0x3981a4,0xb8ddef,0x4267ab}};
        grass=rgb(colors[season][0]); leaf=rgb(colors[season][1]); blossom=rgb(colors[season][2]);
        paint=accent>=0?rgb(accent):rgb(colors[season][3]);
        P stone=rgb(0x78657b),path=rgb(0xffda91),sea=rgb(0x10d9e1);
        constexpr int n=64;
        P rim[n+1];
        for(int i=0;i<=n;i++){
            float a=i*2*pi/n, r=5+.23f*sinf(5*a)+.12f*cosf(9*a);
            rim[i]={r*sinf(a),0,r*cosf(a)*.84f};
        }
        for(int i=0;i<n;i++){
            P a=rim[i],b=rim[i+1];
            tri({0,0,0},a,b,grass);
            quad(a,b,b*1.04f-Y*.33f,a*1.04f-Y*.33f,grass*.91f);
            quad(a*1.04f-Y*.33f,b*1.04f-Y*.33f,b*.74f-Y*1.53f,a*.74f-Y*1.53f,stone);
            tri(a*.74f-Y*1.53f,b*.74f-Y*1.53f,{.29f,-3.45f,0},stone);
            if(i%2==0){
                float q=.6f+rnd()*1.35f;
                rod(a*.84f-Y*q,a*.964f-Y*.29f,.38f,.56f,mix(stone,rgb(0xc88b77),rnd()),6);
                orb(a*.99f-Y*.23f,.36f,grass*(.88f+rnd()*.21f),7);
                if(i%4==0){
                    for(int j=0;j<6;j++)orb(a*(1.055f-.019f*j)-Y*(.29f+.21f*j),.21f-j*.021f,leaf*(.9f+rnd()*.3f),6);
                }
            }
        }
        for(int i=0;i<16;i++){
            float a=i*.393f;
            P p={2.5f*sinf(a),-.76f,2.06f*cosf(a)};
            rod(p*.47f-Y*(1.6f+rnd()*1.4f),p,.23f,1.2f,stone*(.86f+.32f*rnd()),6);
        }
        // Hills and a cedar grove
        for(int i=0;i<9;i++){
            float a=i*.46f-1.8f;
            P p={3.75f*sinf(a),-.05f,-2.65f*cosf(a)};
            float h=.45f+rnd()*.74f;
            ball(p,1.31f,h,1.06f,grass*.94f);
            tree(p+Y*(h-.16f),1.12f+rnd()*.91f,i%3==0?2:1);
        }
        // River and terraced falls
        auto riverX=[](float z){return -.37f+.47f*sinf(z*1.31f);};
        for(int i=0;i<=41;i++){
            float z=i*.17f-2.63f;
            P p={riverX(z),.036f,z};
            ball(p,.68f,.04f,.49f,sea,12);
            if(i%2==0){
                P b=p+X*(i%4?.69f:-.69f);
                ball(b,.14f,.1f,.17f,ivory*.94f);
            }
            if(i%3==0)box(p+P{rnd()*.9f-.45f,.048f,0},.18f,.009f,.034f,ivory);
        }
        P mouth={riverX(4.18f),.061f,4.15f};
        for(int i=0;i<17;i++){
            P p=mouth+X*(.078f*i-.62f);
            P color=mix(sea,ivory,.12f+.65f*rnd());
            float length=2.2f+rnd()*1.6f;
            for(int j=0;j<9;j++){
                float f=float(j)/8;
                P q=p+Z*(f*.92f)-Y*(length*f*f);
                P r=p+Z*((f+.125f)*.92f)-Y*(length*(f+.125f)*(f+.125f));
                quad(q,r,r+X*.092f,q+X*.092f,mix(color,rgb(0xe8fcff),f*f),true);
            }
            float f=fmodf(time*.73f+rnd(),1.f);
            orb(p+Z*(.98f*f+.06f)-Y*(length*f*f),.05f,ivory,6);
        }
        for(int i=0;i<25;i++){
            float u=i/24.f;
            P p={-2.79f+5.95f*u,.018f,.32f+.97f*sinf(u*pi)};
            ball(p,.51f,.026f,.43f,path,9);
        }
        for(int j=0;j<10;j++){
            float x=-1.26f+j*.32f;
            float y=.19f+.24f*sinf(j*pi/9);
            box({x,y,1.25f},.31f,.14f,1.06f,rgb(0xca8750));
            for(int s:{-1,1}){
                if(j%3==0)box({x,y+.23f,1.25f+s*.49f},.09f,.57f,.09f,brown);
                box({x,y+.46f,1.25f+s*.49f},.34f,.075f,.07f,brown);
            }
        }
        house({2.54f,.08f,-.58f},1.09f,-.35f,red,true);
        anchors[0]={2.54f,1.46f,-.58f};
        house({-2.91f,.05f,.05f},.84f,.36f,paint,false);
        anchors[1]={-2.91f,1.27f,.17f};
        P base={-.95f,.17f,-1.88f};
        // The spiral-painted lantern tower
        rod(base-Y*.3f,base+Y*.42f,1.12f,1.03f,ivory,24);
        for(int i=0;i<5;i++){
            float h=.42f+.6f*i;
            rod(base+Y*h,base+Y*(h+.60f),.78f-.052f*i,.728f-.052f*i,i%2?red:ivory,24);
        }
        rod(base+Y*3.42f,base+Y*3.58f,.65f,.81f,dark,24);
        rod(base+Y*3.58f,base+Y*4.33f,.49f,.48f,gold,18);
        for(int j=0;j<10;j++){
            P d={sinf(j*.6283f),0,cosf(j*.6283f)};
            rod(base+Y*3.55f+d*.49f,base+Y*4.33f+d*.49f,.035f,.035f,dark,6);
            rod(base+Y*3.55f+d*.75f,base+Y*3.9f+d*.75f,.021f,.021f,dark,5);
            P e={sinf((j+1)*.6283f),0,cosf((j+1)*.6283f)};
            rod(base+Y*3.9f+d*.75f,base+Y*3.9f+e*.75f,.032f,.032f,dark,5);
        }
        rod(base+Y*4.29f,base+Y*4.93f,.75f,.09f,red,22);
        orb(base+Y*5,.105f,gold);
        for(int i=0;i<3;i++)box(base+P{0,.86f+.98f*i,.77f-.08f*i},.25f,.35f,.07f,dark);
        anchors[2]=base+Y*3.4f;
        // The miniature observatory
        P obs={1.13f,.13f,-2.55f};
        rod(obs,obs+Y*1.41f,.8f,.82f,ivory,20);
        rod(obs+Y*1.36f,obs+Y*1.5f,.95f,.95f,paint,20);
        ball(obs+Y*1.5f,.88f,.85f,.88f,paint,18);
        P lens=obs+P{.72f,2.24f,.72f};
        rod(obs+Y*1.6f,lens,.23f,.26f,ivory);
        rod(lens,lens+P{.16f,.14f,.16f},.28f,.32f,dark);
        anchors[3]=lens;
        // Grove, seasonal garden, fence and path lights
        for(int i=0;i<10;i++){
            float a=(i<5?1:-1)*(.49f+(i%5)*.225f);
            P p={4.47f*sinf(a),-.04f,3.69f*cosf(a)};
            tree(p,.85f+rnd()*.88f,i%4==1?2:(i+1)%2);
        }
        for(int j=0;j<9;j++){
            P p={1.55f+j*.28f,0,3.37f-j*.173f};
            box(p+Y*.24f,.095f,.56f,.095f,ivory);
            slab(p+Y*.34f,{.16f,0,-.1f},Y*.046f,{.022f,0,.044f},ivory);
        }
        for(int j=0;j<72;j++){
            float x=(j%2?1:-1)*(.96f+rnd()*2.56f);
            float z=1.97f+rnd()*(1.9f-abs(x)*.31f);
            orb({x,.08f,z},.044f+rnd()*.07f,j%3?ivory:(j%5?gold:red),5);
        }
        for(int j=0;j<min(8,stage);j++){
            float t=2*pi*j/8;
            P p={1.14f+cosf(t)*.67f,0,2.67f+sinf(t)*.53f};
            rod(p,p+Y*.38f,.022f,.022f,leaf,5);
            orb(p+Y*.42f,.15f,j%2?blossom:gold);
        }
        if(garden==1)tree({1.14f,0,2.67f},1.85f,2);
        if(garden==2){
            P p={1.32f,0,2.67f};
            rod(p,p+Y,.22f,.09f,ivory);
            for(int i=0;i<5;i++){
                float f=i*1.256637f-time;
                P d={cosf(f),sinf(f),0};
                slab(p+Y+Z*.12f+d*.45f,d*.35f,P{-d.y,d.x,0}*.115f,Z*.044f,i%2?paint:red);
            }
            orb(p+Y+Z*.2f,.14f,gold);
        }
        // A little bot
        P bot={-1.83f,.83f+.095f*sinf(2*time),2.38f};
        ball(bot,.39f,.47f,.36f,ivory,12);
        ball(bot+Y*.5f,.58f,.47f,.49f,ivory,16);
        ball(bot+Y*.51f+Z*.27f,.50f,.335f,.28f,dark,16);
        for(int s:{-1,1}){
            ball(bot+P{s*.17f,.54f,.543f},.05f,.09f,.035f,glass);
            orb(bot+X*(s*.457f),.13f,paint);
            orb(bot+P{s*.23f,-.42f,.07f},.146f,brown);
            orb(bot+P{s*.57f,.49f,0},.132f,gold);
        }
        rod(bot+Y*.9f,bot+Y*1.12f,.03f,.03f,dark);
        orb(bot+Y*1.15f,.10f,gold);
        anchors[4]=bot+Y*.46f;
        P air={4.35f,4.52f+.14f*sinf(time),-1.15f};
        for(int j=0;j<12;j++){
            float a=2*pi*j/12;
            ball(air+P{.51f*cosf(a),0,.51f*sinf(a)},.33f,.96f,.33f,j%2?red:ivory,10);
        }
        rod(air-Y*1.1f,air-Y*.47f,.23f,.61f,paint);
        for(int s:{-1,1})rod(air+X*(s*.19f)-Y,air+X*(s*.16f)-Y*1.52f,.018f,.018f,brown,5);
        box(air-Y*1.58f,.43f,.32f,.43f,brown);
        for(int i=0;i<6;i++){
            P p={-4.5f+i*.42f,3.65f+.32f*sinf(i+time),-.5f-i*.34f};
            for(int s:{-1,1}){
                P a=p+P{.15f*s,.08f+.07f*sinf(time*3+i),0};
                rod(p,a,.021f,.032f,dark,5);rod(a,a+P{.13f*s,-.029f,0},.032f,.008f,dark,5);
            }
        }
        for(int i=0;i<7;i++){
            float a=i*2.40f;
            P p={5.7f*cosf(a),-1.83f+1.81f*sinf(a*2),4.76f*sinf(a)};
            if(p.z>0 && p.y>-1.4f)p.y=-2.83f;
            p.x+=.29f*sinf(time*.36f+i);
            for(int j=-2;j<=2;j++){
                float r=.86f-abs(j)*.18f;
                ball(p+P{j*.64f,rnd()*.37f,0},r*1.4f,r*.78f,r,mix(rgb(0xd3e8ff),rgb(0xfffaff),rnd()*.51f+.46f),12,true);
            }
        }
    }
};
struct View {
    P x,y,z;
    float scale,cx,cy;
    P map(P p)const{return {cx+x.dot(p)*scale,cy-y.dot(p)*scale,z.dot(p)};}
};
template<class F>void draw(P a,P b,P c,int w,int h,F act){
    float det=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
    if(abs(det)<.0001f)return;
    int x1=max(0,int(ceilf(min({a.x,b.x,c.x})))),x2=min(w-1,int(max({a.x,b.x,c.x})));
    int y1=max(0,int(ceilf(min({a.y,b.y,c.y})))),y2=min(h-1,int(max({a.y,b.y,c.y})));
    float ux=(c.y-a.y)/det,uy=(a.x-c.x)/det,vx=(a.y-b.y)/det,vy=(b.x-a.x)/det;
    for(int y=y1;y<=y2;y++){
        float u=(x1-a.x)*ux+(y-a.y)*uy,v=(x1-a.x)*vx+(y-a.y)*vy;
        for(int x=x1;x<=x2;x++,u+=ux,v+=vx)
            if(u>=-.00002f&&v>=-.00002f&&u+v<=1.00002f)act(y*w+x,u,v);
    }
}
}
void island(uint8_t *px,int w,int h,float a,float b,float zoom,float time,int season,int stage,int garden,int accent,float *anchors){
    if(!px||w<32||w>3000||h<32||h>3200||season<0||season>3)return;
    Space world;world.build(season,stage,garden,accent,time);
    float sb=sinf(b),cb=cosf(b),sa=sinf(a),ca=cosf(a);
    View eye={{ca,0,-sa},{-sa*sb,cb,-ca*sb},{sa*cb,sb,ca*cb},w*zoom/12.1f,w*.5f,h*.5f+w*.062f};
    if(anchors)for(int i=0;i<5;i++){P p=eye.map(world.anchors[i]);anchors[2*i]=p.x/w;anchors[2*i+1]=p.y/h;}
    int s=w<670?384:768;
    P right=Y.cross(sun).norm();
    View light={right,sun.cross(right),sun,s/16.f,s*.5f,s*.5f};
    vector<float> shadow(s*s,-80),z(w*h,-80);
    for(auto &t:world.tris){
        P p=light.map(t.a),q=light.map(t.b),r=light.map(t.c);
        draw(p,q,r,s,s,[&](int i,float u,float v){
            float h=p.z+(q.z-p.z)*u+(r.z-p.z)*v;
            shadow[i]=max(shadow[i],h);
        });
    }
    for(auto &t:world.tris){
        P p=eye.map(t.a),q=eye.map(t.b),r=eye.map(t.c);
        P l=light.map(t.a),m=light.map(t.b)-l,n=light.map(t.c)-l;
        draw(p,q,r,w,h,[&](int i,float u,float v){
            float h=p.z+(q.z-p.z)*u+(r.z-p.z)*v;
            if(z[i]>=h)return;
            z[i]=h;
            P at=l+m*u+n*v;
            int x=int(at.x),y=int(at.y),count=0;
            if(x>=0&&x<s-1&&y>=0&&y<s-1){
                int k=y*s+x;float ref=at.z+(s==384?.135f:.093f);
                count=(shadow[k]>ref)+(shadow[k+1]>ref)+(shadow[k+s]>ref)+(shadow[k+s+1]>ref);
            }
            P c=mix(t.col,P{t.col.x*.60f+9,t.col.y*.67f+9,t.col.z*.78f+18},count*.25f);
            if(season==2)c=mix(c,{255,147,86},.085f);
            if(season==3)c=mix(c,{135,193,255},.10f);
            for(int j=0;j<3;j++)px[4*i+j]=uint8_t(min(255.f,max(0.f,j==0?c.z:j==1?c.y:c.x)));
            px[4*i+3]=255;
        });
    }
}
