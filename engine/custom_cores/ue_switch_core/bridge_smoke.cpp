#include <windows.h>
#include <string>
#include <cstdio>
int main(int argc,char** argv) {
    auto m=LoadLibraryW(L"bridge.dll");
    if(!m || argc!=4) return 1;
    auto start=(int(*)(const char*,const char*,const char*,const char*))GetProcAddress(m,"emu_start");
    auto stop=(void(*)())GetProcAddress(m,"emu_stop");
    auto input=(void(*)(unsigned,unsigned short))GetProcAddress(m,"emu_send_input");
    if(!start || !stop || !input) return 2;
    std::string root=argv[1];
    for(int i=0;i<2;i++) {
    int rc=start((root+"/ue_switch_libretro.dll").c_str(),argv[2],argv[3],argv[3]);
    printf("start=%d\n",rc); fflush(stdout);
    if(rc) return 3;
    Sleep(600); input(0,256); Sleep(50); input(0,0); Sleep(100);
    stop(); puts("stopped");
    } return 0;
}
