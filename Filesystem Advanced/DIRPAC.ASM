;//////////////////////////////////////////////////////////////////////////////
;//
;//     DIRPAC - Pack remaining entries in directory table
;//
;//         Extra parameters:
;//
;//             [$:<Tn>:]
;//
;//                 Tn          Drive type and number, default :D0:
;//
;//                 Drive type T:
;//                     D       Floppy, TOS double-sided double-density
;//                     F       Floppy, TOS single-sided single-density
;//
;//                 Drive number n:
;//                     0-3
;//
;//
;//         Scanns through the directory-table, and removes any entries previously
;//         marked as deleted. This way existing file-entries will potentially be
;//         packed closer to the start of the table, something which may save a
;//         little time when doing file operations.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC000
;//
;//                 -> First version I have
;//
;//             1.6: Entry at 0xC10B
;//
;//                 -> Version ID written to 0x2700
;//
;//             1.7: Entry at 0xC10B
;//
;//                 -> Flushes excess input characters from the extra parameters
;//
;//             2.0a: Entry at 0x2A0D
;//
;//                 -> Adds support for double-sided floppy disk drives
;//                 -> Has a bug where drive type D can only be selected by use of
;//                    the default drive
;//
;//             2.0b: Entry at 0x2A0D
;//
;//                 -> Fixes the drive-type select bug from v2.0a
;//                 -> Clears any unused directory-entries instead of just setting
;//                    the end-of-directory status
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
; XMON constants
;
DISK_TRACK  EQU     00100H      ; Multiplier for floppy disk track
DISK_SECTOR EQU     00001H      ; Multiplier for floppy disk sector

;
; XMON system calls
;
DCALW       EQU     00070H      ; Reset disk drive with wait
DSRDW       EQU     00073H      ; Read from disk with wait
DSWRW       EQU     00076H      ; Write to disk with wait
DDSRDW      EQU     00097H      ; Read from double-sided disk with wait
DDSWRW      EQU     0009AH      ; Write to double-sided disk with wait

;
; XMON and TOS system data
;
SIGNATURE   EQU     02700H      ; Program signature

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
UPCHAR      EQU     0FE54H      ; Convert single character to uppercase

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
        DB          'DIRPAC'
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Data
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
drive_type:
        DB          0
current_char:
        DB          NULL
drive_number:
        DB          0
input_track_sector:
        DW          00000H
output_track_sector:
        DW          00000H
input_file_entry_countdown:
        DB          0
output_file_entry_countdown:
        DB          0
input_buffer_ptr:
        DW          00000H
output_buffer_ptr:
        DW          00000H

input_data_buffer:
        DS          256
output_data_buffer:
        DS          256


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

start:
        ;
        ; Set default drive to floppy disk drive 0
        ;
        SUB         A
        STA         drive_number
        ;
        ; Clear leading whitespace
        ;
        LHLD        CI_FCB
clear_whitespace_loop:
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          clear_whitespace_loop
        ;
        ; Check if there are any command line arguments
        ;
        CPI         CR
        JZ          pack_dsdd_directory
        ;
        ; Parse and verify drive designator argument
        ;
        CPI         ':'
        JNZ         invalid_drive
        CALL        INCHAR
        RC
        STA         current_char
        CALL        UPCHAR
        STA         drive_type
        CALL        INCHAR
        RC
        STA         current_char
        SUI         '0'
        JM          invalid_drive
        CPI         4
        JP          invalid_drive
        STA         drive_number
        CALL        INCHAR
        RC
        CPI         ':'
        JNZ         invalid_drive
        ;
        ; Verify no more command line arguments
        ;
        CALL        INCHAR
        RC
        STA         current_char
        CPI         CR
        JNZ         invalid_drive
        ;
        ; Check drive type
        ;
        LDA         drive_type
        CPI         'D'
        JZ          pack_dsdd_directory
        CPI         'F'
        JZ          pack_sssd_directory
        JMP         invalid_drive


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Pack directory on double-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

pack_dsdd_directory:
        ;
        ; Reset drive and set up initial addresses/pointers
        ;
        LDA         drive_number
        CALL        DCALW
        RC
        LXI         H,1*DISK_TRACK + 6*DISK_SECTOR
        SHLD        input_track_sector
        SHLD        output_track_sector
        LXI         H,output_data_buffer
        SHLD        output_buffer_ptr
        MVI         A,8
        STA         output_file_entry_countdown
        ;
        ; Pack next sector of the file directory
        ;
d_pack_next_dir_sector:
        ;
        ; Read sector from file table
        ;
        LHLD        input_track_sector
        MOV         B,H
        MOV         C,L
        LXI         H,input_data_buffer
        LDA         drive_number
        CALL        DDSRDW
        RC
        ;
        ; Check each of the 8 file entries in sector
        ;
        LXI         H,input_data_buffer
        SHLD        input_buffer_ptr
        MVI         A,8
        STA         input_file_entry_countdown
d_check_file_entry:
        ;
        ; Keep file if active, otherwise advance to next entry with no action
        ;
        MOV         A,M
        CPI         000H
        JZ          d_keep_file_entry
        LXI         D,020H
        DAD         D
d_check_next_file_entry:
        ;
        ; Store new data pointer and advance counter of entries left in sector
        ;
        SHLD        input_buffer_ptr
        LDA         input_file_entry_countdown
        DCR         A
        STA         input_file_entry_countdown
        JNZ         d_check_file_entry
        ;
        ; Advance current filetable sector-address
        ;
        LHLD        input_track_sector
        INR         L
        MOV         A,L
        CPI         26
        SHLD        input_track_sector
        JNZ         d_pack_next_dir_sector
        ;
        ; Clear remaining file-entries of last sector with active files
        ;
        LHLD        output_buffer_ptr


;//////////////////////////////////////

d_clear_next_file_entry:
        MVI         M,07FH
        INX         H
        MVI         E,31
d_clear_file_entry_loop:
        MVI         M,000H
        INX         H
        DCR         E
        JNZ         d_clear_file_entry_loop
        LDA         output_file_entry_countdown
        DCR         A
        STA         output_file_entry_countdown
        JNZ         d_clear_next_file_entry
        ;
        ; Write sector with some or all cleared file entries
        ;
        LHLD        output_track_sector
        MOV         B,H
        MOV         C,L
        LXI         H,output_data_buffer
        LDA         drive_number
        CALL        DDSWRW
        RC
        ;
        ; Clear all file-entries in the rest of the file table sectors
        ;
        MVI         A,8
        STA         output_file_entry_countdown
        LHLD        output_track_sector
        INR         L
        SHLD        output_track_sector
        MOV         A,L
        LXI         H,output_data_buffer
        CPI         26
        JNZ         d_clear_next_file_entry
        ;
        ; Done packing the directory
        ;
        LXI         D,completed_ok_str
        LHLD        CO_FCB
        CALL        PUT
        RET


;//////////////////////////////////////

d_keep_file_entry:
        ;
        ; Copy file entry between input and output buffers
        ;
        XCHG
        LHLD        output_buffer_ptr
        XCHG
        MVI         B,020H
d_copy_next_file_entry_byte:
        MOV         A,M
        STAX        D
        INX         D
        INX         H
        DCR         B
        JNZ         d_copy_next_file_entry_byte
        ;
        ; Advance to next entry of output buffer
        ;
        XCHG
        SHLD        output_buffer_ptr
        XCHG
        LDA         output_file_entry_countdown
        DCR         A
        STA         output_file_entry_countdown
        JNZ         d_check_next_file_entry
        ;
        ; Output buffer is full, write sector to disk and reset pointers
        ;
        PUSH        H
        LHLD        output_track_sector
        INR         L
        SHLD        output_track_sector
        DCR         L
        MOV         B,H
        MOV         C,L
        LXI         H,output_data_buffer
        SHLD        output_buffer_ptr
        LDA         drive_number
        CALL        DDSWRW
        POP         H
        RC
        MVI         A,8
        STA         output_file_entry_countdown
        JMP         d_check_next_file_entry


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Pack directory on single-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

pack_sssd_directory:
        ;
        ; Reset drive and set up initial addresses/pointers
        ;
        LDA         drive_number
        CALL        DCALW
        RC
        LXI         H,1*DISK_TRACK + 2*DISK_SECTOR
        SHLD        input_track_sector
        SHLD        output_track_sector
        LXI         H,output_data_buffer
        SHLD        output_buffer_ptr
        MVI         A,8
        STA         output_file_entry_countdown
        ;
        ; Pack next sector of the file directory
        ;
pack_next_dir_sector:
        ;
        ; Read sector from file table
        ;
        LHLD        input_track_sector
        MOV         B,H
        MOV         C,L
        LXI         H,input_data_buffer
        LDA         drive_number
        CALL        DSRDW
        RC
        ;
        ; Check each of the 8 file entries in sector
        ;
        LXI         H,input_data_buffer
        SHLD        input_buffer_ptr
        MVI         A,8
        STA         input_file_entry_countdown
check_file_entry:
        ;
        ; Keep file if active, otherwise advance to next entry with no action
        ;
        MOV         A,M
        CPI         000H
        JZ          keep_file_entry
        LXI         D,010H
        DAD         D
check_next_file_entry:
        ;
        ; Store new data pointer and advance counter of entries left in sector
        ;
        SHLD        input_buffer_ptr
        LDA         input_file_entry_countdown
        DCR         A
        STA         input_file_entry_countdown
        JNZ         check_file_entry
        ;
        ; Advance current filetable sector-address
        ;
        LHLD        input_track_sector
        INR         L
        MOV         A,L
        CPI         27
        SHLD        input_track_sector
        JNZ         pack_next_dir_sector
        ;
        ; Clear remaining file-entries of last sector with active files
        ;
        LHLD        output_buffer_ptr


;//////////////////////////////////////

clear_next_file_entry:
        MVI         M,07FH
        INX         H
        MVI         E,15
clear_file_entry_loop:
        MVI         M,000H
        INX         H
        DCR         E
        JNZ         clear_file_entry_loop
        LDA         output_file_entry_countdown
        DCR         A
        STA         output_file_entry_countdown
        JNZ         clear_next_file_entry
        ;
        ; Write sector with some or all cleared file entries
        ;
        LHLD        output_track_sector
        MOV         B,H
        MOV         C,L
        LXI         H,output_data_buffer
        LDA         drive_number
        CALL        DSWRW
        RC
        ;
        ; Clear all file-entries in the rest of the file table sectors
        ;
        MVI         A,8
        STA         output_file_entry_countdown
        LHLD        output_track_sector
        INR         L
        SHLD        output_track_sector
        MOV         A,L
        LXI         H,output_data_buffer
        CPI         27
        JNZ         clear_next_file_entry
        ;
        ; Done packing the directory
        ;
        LXI         D,completed_ok_str
        LHLD        CO_FCB
        CALL        PUT
        RET


;//////////////////////////////////////

keep_file_entry:
        ;
        ; Copy file entry between input and output buffers
        ;
        XCHG
        LHLD        output_buffer_ptr
        XCHG
        MVI         B,010H
copy_next_file_entry_byte:
        MOV         A,M
        STAX        D
        INX         D
        INX         H
        DCR         B
        JNZ         copy_next_file_entry_byte
        ;
        ; Advance to next entry of output buffer
        ;
        XCHG
        SHLD        output_buffer_ptr
        XCHG
        LDA         output_file_entry_countdown
        DCR         A
        STA         output_file_entry_countdown
        JNZ         check_next_file_entry
        ;
        ; Output buffer is full, write sector to disk and reset pointers
        ;
        PUSH        H
        LHLD        output_track_sector
        INR         L
        SHLD        output_track_sector
        DCR         L
        MOV         B,H
        MOV         C,L
        LXI         H,output_data_buffer
        SHLD        output_buffer_ptr
        LDA         drive_number
        CALL        DSWRW
        POP         H
        RC
        MVI         A,8
        STA         output_file_entry_countdown
        JMP         check_next_file_entry


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

invalid_drive:
        LXI         D,invalid_drive_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Flush any remaining input chars
        ;
        LDA         current_char
        CPI         CR
        RZ
flush_next_input_char:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         CR
        JNZ         flush_next_input_char
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings
;//
;//////////////////////////////////////////////////////////////////////////////

completed_ok_str:
        DB          'DIRECTORY PACKED',CR
invalid_drive_str:
        DB          'IMPROPER UNIT SPECIFICATION',CR
