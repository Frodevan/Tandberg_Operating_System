;//////////////////////////////////////////////////////////////////////////////
;//
;//     SYS - Set TOS system switches
;//
;//         Extra parameters:
;//
;//             [$<switch>]
;//
;//                 switch      Switch to set, none clears previously set switch
;//
;//                 Switch sw:
;//
;//                     C       Don't abort EXEC sequence on system error
;//                     S       Disable write-protection feature
;//
;//
;//         Sets or clears the system switch for TOS. This switch is used to change
;//         the behaviour of different functionality in TOS, allthough the switch
;//         may only be set to one unique setting at any time.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC000
;//
;//                 -> First version I have
;//
;//             1.5: Entry at 0xC000
;//
;//                 -> Adds support for lowercase input
;//
;//             1.6: Entry at 0xC000
;//
;//                 -> Version ID written to 0x2700
;//
;//             1.7: Entry at 0xC000
;//
;//                 -> System switch input generalized to values A-Z
;//                 -> Flushes excess input characters from the extra parameters
;//
;//             2.0a: Entry at 0x2800
;//
;//                 -> Adds full verbosity
;//                 -> Checks fot the system switch being between A and Z
;//                 -> Has a bug that any values above upper-case Z are still
;//                    accepted, after attempted to be converted to upper-case,
;//                    which may most likely cause a crash if non-alphabetic values
;//                    are used
;//
;//             2.0b: Entry at 0x2800
;//
;//                 -> Tones down the verbosity to a less excessive level
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; ASCII control characters
;
NULL        EQU     000H        ; Null character
CR          EQU     00DH        ; Cartridge Return

;
; XMON and TOS system data
;
SIGNATURE   EQU     02700H      ; Program signature
SSWITCH     EQU     0272CH      ; TOS system switch

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'SYS',NULL,NULL,NULL
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
        ;
        ; Get and verify system flag from command line arguments
        ;
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        MOV         C,A
        CPI         CR
        JZ          clear_system_flag
        CPI         'A'
        JC          invalid_system_flag
        CPI         'Z' + 1
        JC          valid_system_flag
        SUI         'a' - 'A'
        MOV         C,A
        JMP         valid_system_flag


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Default to clear system flag
        ;
clear_system_flag:
        XRA         A
        STA         SSWITCH
        LXI         D,sys_switch_cleared_str
        JMP         quit_with_message


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Quit with no change or message
        ;
invalid_system_flag:
        ANA         A
        JMP         quit_to_tos


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Update TOS system flag and report a verbose description
        ;
valid_system_flag:
        MOV         A,C
        STA         SSWITCH
        ;
        ; Turn switch value into a 16-bit index value
        ;
        SUI         'A'
        MOV         E,A
        MVI         D,000H
        ;
        ; Get indexed pointer from jumptable of description-print routines
        ;
        LXI         H,switch_description_routines
        DAD         D
        DAD         D
        MOV         E,M
        INX         H
        MOV         D,M
        ;
        ; Jump to pointer
        ;
        XCHG
        PCHL


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print a message before quitting the program
        ;
quit_with_message:
        LHLD        CO_FCB
        CALL        PUT
        RC


;//////////////////////////////////////

        ;
        ; Quit the program and return to TOS
        ;
quit_to_tos:
        MOV         A,C
        ;
        ; Flush excess input arguments
        ;
flush_next_char:
        CPI         CR
        RZ
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        JMP         flush_next_char


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Jumpt-table for routines to print TOS system switch descriptions
        ;
switch_description_routines:
        DW          unused_switch_1
        DW          unused_switch_1
        DW          switch_c_description
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          unused_switch_2
        DW          switch_s_description
        DW          unused_switch_3
        DW          unused_switch_3
        DW          unused_switch_3
        DW          unused_switch_3
        DW          unused_switch_3
        DW          unused_switch_3
        DW          unused_switch_3


;//////////////////////////////////////

unused_switch_1:
        JMP         no_switch_description


;//////////////////////////////////////

switch_c_description:
        LXI         D,switch_c_str
        JMP         quit_with_message


;//////////////////////////////////////

unused_switch_2:
        JMP         no_switch_description


;//////////////////////////////////////

switch_s_description:
        LXI         D,switch_s_str
        JMP         quit_with_message


;//////////////////////////////////////

unused_switch_3:
        JMP         no_switch_description


;//////////////////////////////////////

no_switch_description:
        LXI         D,newline_str
        JMP         quit_with_message


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings
;//
;//////////////////////////////////////////////////////////////////////////////

newline_str:
        DB          CR
sys_switch_cleared_str:
        DB          'SYSTEM SWITCH CLOSED',CR
switch_c_str:
        DB          'BATCH JOB ABORTION SUSPENDED',CR
switch_s_str:
        DB          'FILE PROTECTION SUSPENDED',CR
