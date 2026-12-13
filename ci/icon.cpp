#include "Light.h"
#include <cstdio>
int main(){
    static uint8_t px[1024*1024*4];
    weave(px,1024,1024,1,0,0,-.16,.28,.93,.6,.59,1.45,.5,17,1);
    fwrite(px,1,sizeof(px),stdout);
}
