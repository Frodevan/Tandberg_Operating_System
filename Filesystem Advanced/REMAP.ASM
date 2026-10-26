;//////////////////////////////////////////////////////////////////////////////
;//
;//     REMAP - Regenerate sector map file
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
;//         Regenerates the mapfile based on the blocks allocated to all the files
;//         currently present in the file directory. This tool will reverse any
;//         manual alteration to ISIS.MAP, for instances sector-reservations done
;//         by tools like DROP.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC000
;//
;//                 -> First version I have
;//                 -> Has a bug where only the first half of the mapfile is
;//                    written back to the disk after remapping
;//                 -> Has a bug where a file entry with no linking block will skip
;//                    mapping the remaining entries of the current block of the
;//                    directory
;//
;//             1.3: Entry at 0xC000
;//
;//                 -> Fixes the write bug from v1.2
;//
;//             1.5: Entry at 0xC000
;//
;//                 -> Accepts lowercase input
;//                 -> Adds a status print after remapping is done
;//
;//             1.6: Entry at 0xC000
;//
;//                 -> Version ID written to 0x2700
;//
;//             2.0: Entry at 0x2800
;//
;//                 -> Adds support for drive type D
;//                 -> Changes the default drive to :D0:
;//                 -> Stop parsing the directory at the start of the final block
;//                    of unused file entries
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; Flag values
;
FALSE       EQU     0           ; Boolean False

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
LOCDIR      EQU     0FD85H      ; Look up filetable entry of filename on disk
DNEXTFILE   EQU     0FDB8H      ; Get next file on double-sided disk

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer

;
; TOS Errors
;
ERROR_11    EQU     011H        ; IMPROPER UNIT SPECIFICATION
ERROR_13    EQU     013H        ; DRIVE NUMBER NOT 0-3
ERROR_1D    EQU     01DH        ; COMMAND UNIT NOT :FN: OR :MN:
ERROR_35    EQU     035H        ; TRACK NUMBER > 76
ERROR_36    EQU     036H        ; SECTOR NUMBER = 0 OR > 26


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'REMAP',NULL
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
        ;
        ; Check if a drive designator has been provided as a command line arg
        ;
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        STA         input_char
        CPI         CR
        JZ          drive_ready
        ;
        ; Get custom drive designator and verify drive number
        ;
        CPI         ':'
        JNZ         invalid_input
        CALL        INCHAR
        RC
        STA         input_char
        CALL        to_uppercase
        STA         drive_type
        CALL        INCHAR
        RC
        STA         input_char
        SUI         '0'
        CPI         4
        JNC         invalid_drive_nr
        STA         drive_number
        CALL        INCHAR
        RC
        STA         input_char
        CPI         ':'
        JNZ         invalid_input
        ;
        ; Flush any remaining command line arguments
        ;
flush_next_char:
        CALL        INCHAR
        RC
        CPI         CR
        JNZ         flush_next_char
        STA         input_char
drive_ready:
        ;
        ; Verify valid drive type
        ;
        LDA         drive_type
        CPI         'D'
        JZ          d_start_remap
        CPI         'F'
        JZ          f_start_remap
        JMP         invalid_drive_type


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Convert ASCII character in A to uppercase
        ;
to_uppercase:
        CPI         'a'
        RM
        CPI         'z'+1
        RP
        ANI         0DFH
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

invalid_drive_nr:
        MVI         B,ERROR_13
        JMP         flush_input_after_error

invalid_input:
        MVI         B,ERROR_11
        JMP         flush_input_after_error

invalid_drive_type:
        MVI         B,ERROR_1D
        JMP         flush_input_after_error


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print status message
        ;
remap_complete:
        LXI         D,remapping_done_str
        LHLD        CO_FCB
        CALL        PUT
        RET


;//////////////////////////////////////////////////////////////////////////////

flush_input_after_error:
        ;
        ; Flush remaining command line arguments
        ;
        LDA         input_char
flush_next_char_after_error:
        CPI         CR
        JZ          quit_with_error
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        JMP         flush_next_char_after_error

quit_with_error:
        MOV         A,B
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Data
;//
;//////////////////////////////////////////////////////////////////////////////

drive_number:
        DB          0
input_char:
        DB          NULL
drive_type:
        DB          'D'
disk_mapfile_block_1_ref:
        DS          2
disk_mapfile_block_2_ref:
        DS          2
linking_block_buffer:
        DS          256
dir_linking_block_ptr:
        DS          2
dir_block_count:
        DS          1
dir_data_buffer:
        DS          256
file_entry_linking_block_ref_ptr:
        DS          2
file_entry_counter:
        DS          1
file_entry_linking_block_buffer:
        DS          256
file_entry_linking_block_ptr:
        DS          2
file_entry_next_linking_block_ref:
        DS          2
file_linking_block_count:
        DS          1
mapfile_data_buffer:
        DS          512
file_entry_status_byte_ptr:
        DS          2


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Remap double-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

d_start_remap:
        ;
        ; Get block addresses to disk mapfile data
        ;
        LXI         H,1*DISK_TRACK + 1*DISK_SECTOR
        SHLD        disk_mapfile_block_1_ref
        INX         H
        SHLD        disk_mapfile_block_2_ref
        ;
        ; Clear RAM to be used as mapfile data buffer
        ;
        LXI         H,mapfile_data_buffer
        LXI         B,512
d_clear_next_byte:
        MVI         M,000H
        INX         H
        DCX         B
        MOV         A,C
        ORA         B
        JNZ         d_clear_next_byte
        ;
        ; Load error-file blocklist, and map all blocks declared by it
        ;
        LXI         B,1*DISK_TRACK + 3*DISK_SECTOR
        LXI         H,file_entry_linking_block_buffer
        SHLD        file_entry_linking_block_ptr
        LDA         drive_number
        CALL        DDSRDW
        RC
        MVI         A,2*32
        STA         file_linking_block_count
        CALL        d_map_blocklist
        RC
        ;
        ; Load directory-file blocklists, and map all blocks declared by it
        ;
        LXI         B,1*DISK_TRACK + 4*DISK_SECTOR
        LXI         H,file_entry_linking_block_buffer
        LDA         drive_number
        CALL        DDSRDW
        RC
        LXI         H,file_entry_linking_block_buffer
        LXI         D,2*20
        DAD         D
        SHLD        file_entry_linking_block_ptr
        MVI         A,2*(64 - 20)
        STA         file_linking_block_count
        CALL        d_map_blocklist
        RC
        LXI         B,1*DISK_TRACK + 5*DISK_SECTOR
        LXI         H,file_entry_linking_block_buffer
        SHLD        file_entry_linking_block_ptr
        LDA         drive_number
        CALL        DDSRDW
        RC
        MVI         A,2*64
        STA         file_linking_block_count
        CALL        d_map_blocklist
        RC
        ;
        ; Set up directory iterator
        ;
        XRA         A
        STA         d_directory_iterator
        LDA         drive_number
        STA         d_directory_iterator + 001H
        ;
        ; Scan through directory
        ;
d_check_next_file:
        LXI         H,d_directory_iterator
        CALL        DNEXTFILE
        JC          d_abort_operation
        ;
        ; Check for end of directory block
        ;
        MOV         A,M
        CPI         07FH
        JZ          d_remap_files_done
        ANA         A
        JNZ         d_check_next_file
        ;
        ; Get linking block reference of next file entry in the directory block
        ;
        SHLD        file_entry_status_byte_ptr
        LXI         D,01EH
        DAD         D
        SHLD        file_entry_linking_block_ref_ptr
        MOV         C,M
        INX         H
        MOV         B,M
d_remap_next_linking_block_of_file:
        ;
        ; Verify that linking block reference of file entry is active
        ;
        MOV         A,C
        ORA         B
        JZ          d_check_next_file
        ;
        ; Mark next linking block of file as used in the mapfile
        ;
        CALL        d_verify_block_reference
        RC
        CALL        d_mark_block_in_mapfile
        ;
        ; Load linking block, saving the reference to the next block in chain
        ;
        LDA         drive_number
        LXI         H,file_entry_linking_block_buffer
        CALL        DDSRDW
        RC
        INX         H
        INX         H
        MOV         E,M
        INX         H
        MOV         D,M
        INX         H
        SHLD        file_entry_linking_block_ptr
        XCHG
        SHLD        file_entry_next_linking_block_ref
        ;
        ; Prepare to go through all data-blocks defined by linking block
        ;
        MVI         A,2*63
        STA         file_linking_block_count
        CALL        d_map_blocklist
        RC
        ;
        ; Advance to next linking block in file linking-block chain
        ;
        LHLD        file_entry_next_linking_block_ref
        MOV         B,H
        MOV         C,L
        JMP         d_remap_next_linking_block_of_file


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Abort operation without updating map-file
        ;
d_abort_operation:
        ANA         A
        STC
        RNZ


;//////////////////////////////////////

        ;
        ; Write newly generated mapfile back to disk
        ;
d_remap_files_done:
        LHLD        disk_mapfile_block_1_ref
        MOV         B,H
        MOV         C,L
        LXI         H,mapfile_data_buffer
        LDA         drive_number
        CALL        DDSWRW
        RC
        LHLD        disk_mapfile_block_2_ref
        MOV         B,H
        MOV         C,L
        LXI         H,mapfile_data_buffer + 256
        LDA         drive_number
        CALL        DDSWRW
        RC
        JMP         remap_complete


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Go through the data-blocks in a list of blocks at HL
        ;
d_map_blocklist:
        ;
        ; Check the next data-block in the list
        ;
d_check_next_data_block_ref:
        ;
        ; Check for end of linking block
        ;
        LDA         file_linking_block_count
        ANA         A
        RZ
        ;
        ; Get next data block reference from linking block
        ;
        LHLD        file_entry_linking_block_ptr
        MOV         C,M
        INX         H
        MOV         B,M
        INX         H
        SHLD        file_entry_linking_block_ptr
        DCR         A
        STA         file_linking_block_count
        ;
        ; Check if data block is in use
        ;
        MOV         A,C
        ORA         B
        RZ
        ;
        ; Mark data block in mapfile
        ;
        CALL        d_verify_block_reference
        RC
        CALL        d_mark_block_in_mapfile
        JMP         d_check_next_data_block_ref


;//////////////////////////////////////////////////////////////////////////////

d_mark_block_in_mapfile:
        PUSH        B
        ;
        ; Get track number without head nr
        ;
        MOV         A,B
        STA         d_current_track_and_head
        ANI         07FH
        MOV         B,A
        ;
        ; Reserve block in mapfile pt1: Multiply track nr with 26 * 2
        ;
        MVI         H,000H
        MOV         L,B
        DAD         H
        PUSH        H
        DAD         H
        DAD         H
        PUSH        H
        DAD         H
        POP         D
        DAD         D
        POP         D
        DAD         D
        DAD         H
        ;
        ; Reserve block in mapfile pt2: Add another 26 if on head 1
        ;
        LDA         d_current_track_and_head
        ANA         A
        JP          d_absolute_sector_nr_ready
        LXI         D,26
        DAD         D
d_absolute_sector_nr_ready:
        ;
        ; Reserve block in mapfile pt3: Add sector nr - 1 to get map bit index
        ;
        LXI         D,000H
        MOV         E,C
        DAD         D
        DCX         H
        ;
        ; Reserve block in mapfile pt4: Subtract tracks without any blocks
        ;
        LXI         D,-3*26
        DAD         D
        ;
        ; Reserve block in mapfile pt5: Modulus index by 8 to get bit nr
        ;
        MOV         A,L
        ANI         007H
        MOV         C,A
        ;
        ; Reserve block in mapfile pt6: Divide index by 8 to get byte nr
        ;
        MOV         A,H
        RLC
        RLC
        RLC
        RLC
        RLC
        ANI         0E0H
        MOV         B,A
        MOV         A,L
        RRC
        RRC
        RRC
        ANI         01FH
        ORA         B
        MOV         L,A
        MOV         A,H
        RRC
        RRC
        RRC
        ANI         01FH
        MOV         H,A
        ;
        ; Reserve block in mapfile pt7: Set up pointer and bit mask
        ;
        LXI         D,mapfile_data_buffer
        DAD         D
        INR         C
        MVI         A,080H
d_shift_bitmask_loop:
        DCR         C
        JZ          d_bitmask_ready
        RRC
        ANI         07FH
        JMP         d_shift_bitmask_loop

d_bitmask_ready:
        ;
        ; Reserve block in mapfile pt8: Mark block as reserved
        ;
        ORA         M
        MOV         M,A
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Verify that block ref is within the bounds of the geometry of a disk
        ;
d_verify_block_reference:
        ;
        ; Check track number of block reference
        ;
        MOV         A,B
        ANI         07FH
        CPI         77
        CMC
        MVI         A,ERROR_35
        RC
        ;
        ; Check sector number of block reference
        ;
        MOV         A,C
        CPI         1
        MVI         A,ERROR_36
        RC
        MOV         A,C
        CPI         27
        CMC
        MVI         A,ERROR_36
        RET


;//////////////////////////////////////////////////////////////////////////////

d_directory_iterator:
        DB          FALSE
        DB          0
        DW          linking_block_buffer
        DW          dir_data_buffer
        DW          00000H
        DW          00000H
        DW          0*DISK_TRACK + 0*DISK_SECTOR


;//////////////////////////////////////

d_current_track_and_head:
        DB          000H


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Remap single-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

f_start_remap:
        ;
        ; Get block addresses to disk mapfile data
        ;
        LXI         H,f_mapfile_name_str
        CALL        f_get_file_linking_block
        RC
        LHLD        linking_block_buffer + 004H
        SHLD        disk_mapfile_block_1_ref
        LHLD        linking_block_buffer + 006H
        SHLD        disk_mapfile_block_2_ref
        ;
        ; Clear RAM to be used as mapfile data buffer
        ;
        LXI         H,mapfile_data_buffer
        MVI         A,255
        MVI         M,000H
f_clear_next_byte:
        INX         H
        MVI         M,000H
        DCR         A
        JNZ         f_clear_next_byte
        ;
        ; Prepare to scan through all entries in the file directory
        ;
        LXI         H,f_dirfile_name_str
        CALL        f_get_file_linking_block
        RC
        LXI         D,004H
        DAD         D
        SHLD        dir_linking_block_ptr
        MVI         A,25
        STA         dir_block_count
        ;
        ; Scan through directory, marking used blocks in a new mapfile
        ;
f_scan_next_directory_block:
        ;
        ; Check if we are at the end of the directory
        ;
        LDA         dir_block_count
        ORA         A
        JZ          f_remap_files_done
        ;
        ; Get next data block reference from directory linking block
        ;
        LHLD        dir_linking_block_ptr
        MOV         C,M
        INX         H
        MOV         B,M
        INX         H
        SHLD        dir_linking_block_ptr
        DCR         A
        STA         dir_block_count
        ;
        ; Check if data block reference is active
        ;
        MOV         A,C
        ORA         B
        JZ          f_remap_files_done
        ;
        ; Read data block of directory, based on reference from linking block
        ;
        LDA         drive_number
        LXI         H,dir_data_buffer
        CALL        DSRDW
        RC
        SHLD        file_entry_status_byte_ptr
        ;
        ; Point to linking block address of the first file entry in the block
        ;
        LXI         D,00EH
        DAD         D
        SHLD        file_entry_linking_block_ref_ptr
        ;
        ; Prepare to remap all files in the block
        ;
        MVI         A,8
        STA         file_entry_counter
f_check_next_file:
        ;
        ; Check for end of directory block
        ;
        LDA         file_entry_counter
        ORA         A
        JZ          f_scan_next_directory_block
        ;
        ; Get linking block reference of next file entry in the directory block
        ;
        LHLD        file_entry_linking_block_ref_ptr
        MOV         C,M
        INX         H
        MOV         B,M
        LXI         D,00FH
        DAD         D
        SHLD        file_entry_linking_block_ref_ptr
        DCR         A
        STA         file_entry_counter
        ;
        ; Check if file entry is an active file
        ;
        LHLD        file_entry_status_byte_ptr
        MOV         A,M
        INX         D
        DAD         D
        SHLD        file_entry_status_byte_ptr
        CPI         07FH
        JZ          f_remap_files_done
        ANA         A
        JNZ         f_check_next_file
        ;
        ; Verify that linking block reference of file entry is active
        ;
        MOV         A,C
        ORA         B
        JZ          f_scan_next_directory_block
        ;
        ; Go through linking block chain of file, adding any blocks used to map
        ;
f_remap_next_linking_block_of_file:
        ;
        ; Mark next linking block of file as used in the mapfile
        ;
        CALL        f_verify_block_reference
        RC
        CALL        f_mark_block_in_mapfile
        ;
        ; Load linking block, saving the reference to the next block in chain
        ;
        LDA         drive_number
        LXI         H,file_entry_linking_block_buffer
        CALL        DSRDW
        RC
        INX         H
        INX         H
        MOV         E,M
        INX         H
        MOV         D,M
        INX         H
        SHLD        file_entry_linking_block_ptr
        XCHG
        SHLD        file_entry_next_linking_block_ref
        ;
        ; Prepare to go through all data-blocks defined by linking block
        ;
        MVI         A,2*31
        STA         file_linking_block_count
f_check_next_data_block_ref:
        ;
        ; Check for end of linking block
        ;
        LDA         file_linking_block_count
        ORA         A
        JZ          f_advance_to_next_linking_block
        ;
        ; Get next data block reference from linking block
        ;
        LHLD        file_entry_linking_block_ptr
        MOV         C,M
        INX         H
        MOV         B,M
        INX         H
        SHLD        file_entry_linking_block_ptr
        DCR         A
        STA         file_linking_block_count
        ;
        ; Check if data block is in use
        ;
        MOV         A,C
        ORA         B
        JZ          f_advance_to_next_linking_block
        ;
        ; Mark data block in mapfile
        ;
        CALL        f_verify_block_reference
        RC
        CALL        f_mark_block_in_mapfile
        JMP         f_check_next_data_block_ref

f_advance_to_next_linking_block:
        ;
        ; Advance to next linking block in file linking-block chain
        ;
        LHLD        file_entry_next_linking_block_ref
        MOV         B,H
        MOV         C,L
        ;
        ; Check if last linking block
        ;
        MOV         A,L
        ORA         H
        JZ          f_check_next_file
        JMP         f_remap_next_linking_block_of_file

f_remap_files_done:
        ;
        ; Write newly generated mapfile back to disk
        ;
        LHLD        disk_mapfile_block_1_ref
        MOV         B,H
        MOV         C,L
        LXI         H,mapfile_data_buffer
        LDA         drive_number
        CALL        DSWRW
        RC
        LHLD        disk_mapfile_block_2_ref
        MOV         B,H
        MOV         C,L
        LXI         H,mapfile_data_buffer + 128
        LDA         drive_number
        CALL        DSWRW
        RC
        JMP         remap_complete


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Read linking block of file
        ;
f_get_file_linking_block:
        ;
        ; Get file entry of requested file
        ;
        LDA         drive_number
        CALL        LOCDIR
        RC
        ;
        ; Get linking block reference from file entry
        ;
        LXI         D,00EH
        DAD         D
        MOV         C,M
        INX         H
        MOV         B,M
        ;
        ; Read linking block into a buffer
        ;
        LDA         drive_number
        LXI         H,linking_block_buffer
        CALL        DSRDW
        RET


;//////////////////////////////////////////////////////////////////////////////

f_mark_block_in_mapfile:
        PUSH        B
        ;
        ; Reserve block in mapfile pt1: Multiply track nr with 26
        ;
        MVI         H,000H
        MOV         L,B
        DAD         H
        PUSH        H
        DAD         H
        DAD         H
        PUSH        H
        DAD         H
        POP         D
        DAD         D
        POP         D
        DAD         D
        ;
        ; Reserve block in mapfile pt2: Add sector nr - 1 to get map bit index
        ;
        MVI         D,000H
        MOV         E,C
        DAD         D
        DCX         H
        ;
        ; Reserve block in mapfile pt3: Modulus index by 8 to get bit nr
        ;
        MOV         A,L
        ANI         007H
        MOV         C,A
        ;
        ; Reserve block in mapfile pt4: Divide index by 8 to get byte nr
        ;
        MOV         A,H
        RLC
        RLC
        RLC
        RLC
        RLC
        ANI         0E0H
        MOV         B,A
        MOV         A,L
        RRC
        RRC
        RRC
        ANI         01FH
        ORA         B
        MOV         L,A
        MOV         A,H
        RRC
        RRC
        RRC
        ANI         01FH
        MOV         H,A
        ;
        ; Reserve block in mapfile pt5: Set up pointer and bit mask
        ;
        LXI         D,mapfile_data_buffer
        DAD         D
        INR         C
        MVI         A,080H
f_shift_bitmask_loop:
        DCR         C
        JZ          f_bitmask_ready
        RRC
        ANI         07FH
        JMP         f_shift_bitmask_loop

f_bitmask_ready:
        ;
        ; Reserve block in mapfile pt6: Mark block as reserved
        ;
        ORA         M
        MOV         M,A
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Verify that block ref is within the bounds of the geometry of a disk
        ;
f_verify_block_reference:
        ;
        ; Check track number of block reference
        ;
        MOV         A,B
        CPI         77
        CMC
        MVI         A,ERROR_35
        RC
        ;
        ; Check sector number of block reference
        ;
        MOV         A,C
        CPI         1
        MVI         A,ERROR_36
        RC
        MOV         A,C
        CPI         27
        CMC
        MVI         A,ERROR_36
        RET


;//////////////////////////////////////////////////////////////////////////////

f_dirfile_name_str:
        DB          'ISIS',NULL,NULL
        DB          'DIR'

f_mapfile_name_str:
        DB          'ISIS',NULL,NULL
        DB          'MAP'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings
;//
;//////////////////////////////////////////////////////////////////////////////

remapping_done_str:
        DB          'DISKETTE MAP RE-ESTABLISHED',CR
