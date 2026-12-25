# Make two openMSX machines from the built ROMs: T_std (official C-BIOS) and T_xrx (TARGET_XRX), with the
# board's slots: RAM in 3-0, Sub-ROM in 3-1. Usage: setup.py <repository> <work folder>
import hashlib,os,sys
R=sys.argv[1]+'/'; H=sys.argv[2]+'/home/share/machines/'
m=open(R+'configs/openMSX/C-BIOS_MSX2+.xml').read()
dev=m[m.index('    <PPI id'):m.index('  </devices>')]
dev=dev.replace('cbios-msx2+.cmos','NAME.cmos')
for name,d in (('std','derived/bin/'),('xrx','derived/xrx/bin/')):
    main=open(R+d+'cbios_main_msx2+.rom','rb').read(); sub=open(R+d+'cbios_sub.rom','rb').read()
    if name=='xrx':
        z=bytes.fromhex('afed3908ed39093ee0ed390e3e04ed3911'); assert main.count(z)==1
        main=main.replace(z,b'\xaf'+bytes(16))        # the Z380's OUT0 lines: not for openMSX's Z80
    os.makedirs(H+'T_'+name,exist_ok=True)
    for f,b in (('main',main),('sub',sub)): open(f'{H}T_{name}/{f}.rom','wb').write(b)
    rom=lambda f,b,base,size:f'<ROM id="{f}"><rom><sha1>{hashlib.sha1(b).hexdigest()}</sha1><filename>{f}.rom</filename></rom><mem base="{base}" size="{size}"/></ROM>'
    open(f'{H}T_{name}/hardwareconfig.xml','w').write(f'''<?xml version="1.0" ?>
<!DOCTYPE msxconfig SYSTEM 'msxconfig2.dtd'>
<msxconfig><info><manufacturer>T</manufacturer><code>{name}</code><release_year>2026</release_year><description>t</description><type>MSX2+</type></info>
<MapperReadBackBits>largest</MapperReadBackBits><CassettePort/><devices>
<primary slot="0">{rom('main',main,'0x0000','0x8000')}</primary><primary external="true" slot="1"/><primary external="true" slot="2"/>
<primary slot="3"><secondary slot="0"><MemoryMapper id="Main RAM"><size>128</size><mem base="0x0000" size="0x10000"/></MemoryMapper></secondary>
<secondary slot="1">{rom('sub',sub,'0x0000','0x4000')}</secondary><secondary slot="2"/><secondary slot="3"/></primary>
{dev.replace('NAME',name)}</devices></msxconfig>''')
