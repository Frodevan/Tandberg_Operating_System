;//////////////////////////////////////////////////////////////////////////////
;//
;//     RENAME - Rename a file
;//
;//         Extra parameters:
;//
;//             $[:<Tn>:]<old>,<new>
;//
;//                 Tn          Drive type and number, default :D0:
;//                 old         File to rename
;//                 new         New name to give file
;//
;//                 Drive type T:
;//                     D       Floppy, TOS double-sided double-density
;//                     F       Floppy, TOS single-sided single-density
;//                     I       Floppy, IBM 3740 double-sided double-density
;//                     J       Floppy, IBM 3740 single-sided single-density
;//
;//                 Drive number n:
;//                     0-3
;//
;//
;//         Renames a file. Some things are checked, for instance that the file
;//         exists and that no file with the new name exists. Write-protected,
;//         system- and format-files will typically be reserved from renaming,
;//         unless the system-flag is set to S using the SYS command in advance.
;//         Though, be adviced that changing the name of the format files may break
;//         the file-system of a disk.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC000
;//
;//                 -> First version I have
;//                 -> Has a bug where the file-extension deliminer is printed even
;//                    if the file has no extension
;//                 -> Has a bug where it assumes mapfile will be loaded when file
;//                    is looked up. Depending on XMON version, this may not always
;//                    be the case.
;//
;//             1.3: Entry at 0xC103
;//
;//                 -> Adds support for A and I drive types
;//                 -> Major rewrite in code for parsing and storing drive type
;//                 -> Fixes the v1.2 mapfile bug
;//
;//             1.5a: Entry at 0xC000
;//
;//                 -> Fixes file-extension deliminer bug from v1.2
;//                 -> Flushes excess input on exit
;//
;//             1.5b: Entry at 0xC104
;//
;//                 -> Recognizes B and J as valid drive types
;//                 -> Introduces a bug where drive types B and J are reported to
;//                    the user as type A and I respectively
;//
;//             1.6a: Entry at 0xC0AA
;//
;//                 -> Reverts all changes from v1.5b
;//                 -> Version ID written to 0x2700
;//
;//             1.6b: Entry at 0xC0AA
;//
;//                 -> Re-introduces support for the B and J drive types without
;//                    the bug in v1.5b
;//
;//             2.0a: Entry at 0x2827
;//
;//                 -> Adds support for double-density IBM and TOS drive types
;//                 -> Removes support for tape
;//                 -> Makes :D0: the default drive
;//                 -> Tabulates out printed TOS filenames
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; ASCII control characters
;
CR          EQU     00DH        ; Cartridge Return

;
; XMON constants
;
DISK_TRACK  EQU     00100H      ; Multiplier for floppy disk track
DISK_SECTOR EQU     00001H      ; Multiplier for floppy disk sector

;
; XMON system calls
;
DSWRW       EQU     00076H      ; Write to disk with wait
DSRAW       EQU     0007CH      ; Read from disk with wait and translate EBCDIC to ASCII
DSWAW       EQU     0007FH      ; Translate ASCII to EBCDIC and write to disk with wait
LOCDIR      EQU     00085H      ; Look up filetable entry of filename on disk
DDSWRW      EQU     0009AH      ; Write to double-sided disk with wait
DLOCDIR     EQU     000CDH      ; Look up filetable entry of filename on double-sided disk

;
; XMON and TOS system data
;
BUF2        EQU     02600H      ; Sector data of last filesystem operation
SIGNATURE   EQU     02700H      ; Program signature
SSWITCH     EQU     0272CH      ; TOS system switch
TRK         EQU     02731H      ; Pointer to block address of next directory data block

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
OUTCHAR     EQU     0FD0CH      ; Output single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR
DFILENAME   EQU     0FDBBH      ; Input TOS filename for double-sided disk
FILENAME    EQU     0FDCDH      ; Input TOS filename
IBFIL       EQU     0FDD0H      ; Input IBM-3740 filename

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer

;
; TOS Errors
;
ERROR_20    EQU     020H        ; DELETED DATA RECORD
ERROR_38    EQU     038H        ; ROUTINE NOT AVAILABLE

;
; TOS file attributes
;
ATTR_S      EQU     002H        ; System file
ATTR_W      EQU     004H        ; Write-protected file
ATTR_F      EQU     080H        ; Format file

;
; TOS-II file attributes byte 1
;
ATTR_S_DSDD EQU     004H        ; System file
ATTR_W_DSDD EQU     040H        ; Write-protected file

;
; TOS-II file attributes byte 3
;
ATTR_F_DSDD EQU     020H        ; Format file


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'RENAME'
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Data
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
old_file_dir_entry_ptr:
        DW          00000H

drive_nr:
        DB          0
ibm_read_call_ptr:
        DS          2
ibm_write_call_ptr:
        DS          2
input_char:
        DS          1
old_filename:
        DS          13
new_filename:
        DS          13

drive_designator_str:
        DB          ':D0:',CR


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

start:
        ;
        ; Scan for first character of mandatory command line argument
        ;
        SUB         A
        STA         drive_nr
scan_for_first_char:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        STA         input_char
        CPI         ' '
        JZ          scan_for_first_char
        CPI         CR
        RZ
        ;
        ; Parse optional drive designator before filename
        ;
        CPI         ':'
        JNZ         drive_set
        CALL        INCHAR
        RC
        STA         input_char
        CPI         CR
        JZ          invalid_drive
        CALL        to_uppercase
        STA         drive_designator_str + 1
        ;
        ; Parse drive number
        ;
        CALL        INCHAR
        RC
        STA         input_char
        STA         drive_designator_str + 2
        SUI         '0'
        JC          invalid_drive
        CPI         4
        JNC         invalid_drive
        STA         drive_nr
        ;
        ; Check drive designator closure
        ;
        CALL        INCHAR
        RC
        STA         input_char
        CPI         ':'
        JNZ         invalid_drive
        CALL        INCHAR
        RC
        STA         input_char
drive_set:
        ;
        ; Check device type
        ;
        LDA         drive_designator_str + 1
        CPI         'D'
        JZ          rename_tos_dsdd_file
        CPI         'F'
        JZ          rename_tos_sssd_file
        CPI         'I'
        JZ          rename_ibm_dsdd_file
        CPI         'J'
        JZ          rename_ibm_sssd_file
        JMP         invalid_drive


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Rename double-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_tos_dsdd_file:
        ;
        ; Get filename for TOS-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        CALL        DFILENAME
        RC
        STA         input_char
        CPI         ','
        JNZ         invalid_input
        ;
        ; Skip whitespaces between deliminator and new filename
        ;
d_scan_for_new_filename:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          d_scan_for_new_filename
        ;
        ; Get new filename and verify end of command line arguments
        ;
        LXI         D,new_filename
        CALL        DFILENAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Get file entry of new filename, and verify it does not already exist
        ;
        LXI         H,new_filename
        LDA         drive_nr
        CALL        DLOCDIR
        RC
        MOV         A,M
        ANA         A
        JZ          new_tos_file_exists
        ;
        ; Get file entry of old filename, and verify it does exist
        ;
        LXI         H,old_filename
        LDA         drive_nr
        CALL        DLOCDIR
        RC
        MOV         A,M
        ANA         A
        JNZ         old_tos_file_not_found
        ;
        ; Check if file is protected, unless system switch is set to S
        ;
        SHLD        old_file_dir_entry_ptr
        LDA         SSWITCH
        CPI         'S'
        JZ          d_commit_to_rename
        LXI         D,00EH
        DAD         D
        MOV         A,M
        ANI         ATTR_S_DSDD + ATTR_W_DSDD
        JNZ         old_file_protected
        INX         H
        INX         H
        MOV         A,M
        ANI         ATTR_F_DSDD
        JNZ         old_file_protected
d_commit_to_rename:
        ;
        ; Replace old filename with new in file entry
        ;
        LHLD        old_file_dir_entry_ptr
        INX         H
        MVI         B,13
        LXI         D,new_filename
d_copy_filename_loop:
        LDAX        D
        MOV         M,A
        INX         D
        INX         H
        DCR         B
        JNZ         d_copy_filename_loop
        ;
        ; Write changes in file table back to disk
        ;
        LHLD        TRK
        DCX         H
        MOV         B,M
        DCX         H
        MOV         C,M
        LXI         H,BUF2
        LDA         drive_nr
        CALL        DDSWRW
        RC
        JMP         tos_file_rename_done


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Rename single-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_tos_sssd_file:
        ;
        ; Get filename for Intel-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        CALL        FILENAME
        RC
        STA         input_char
        CPI         ','
        JNZ         invalid_input
        ;
        ; Skip whitespaces between deliminator and new filename
        ;
f_scan_for_new_filename:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          f_scan_for_new_filename
        ;
        ; Get new filename and verify end of command line arguments
        ;
        LXI         D,new_filename
        CALL        FILENAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Get file entry of new filename, and verify it does not already exist
        ;
        LXI         H,new_filename
        LDA         drive_nr
        CALL        LOCDIR
        RC
        MOV         A,M
        ANA         A
        JZ          new_tos_file_exists
        ;
        ; Get file entry of old filename, and verify it does exist
        ;
        LXI         H,old_filename
        LDA         drive_nr
        CALL        LOCDIR
        RC
        MOV         A,M
        ANA         A
        JNZ         old_tos_file_not_found
        ;
        ; Check if file is protected, unless system switch is set to S
        ;
        SHLD        old_file_dir_entry_ptr
        LDA         SSWITCH
        CPI         'S'
        JZ          f_commit_to_rename
        LXI         D,00AH
        DAD         D
        MOV         A,M
        ANI         ATTR_S + ATTR_W + ATTR_F
        JNZ         old_file_protected
f_commit_to_rename:
        ;
        ; Replace old filename with new in file entry
        ;
        LHLD        old_file_dir_entry_ptr
        INX         H
        MVI         B,9
        LXI         D,new_filename
f_copy_filename_loop:
        LDAX        D
        MOV         M,A
        INX         D
        INX         H
        DCR         B
        JNZ         f_copy_filename_loop
        ;
        ; Write changes in file table back to disk
        ;
        LHLD        TRK
        DCX         H
        MOV         B,M
        DCX         H
        MOV         C,M
        LXI         H,BUF2
        LDA         drive_nr
        CALL        DSWRW
        RC
        JMP         tos_file_rename_done


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Rename double-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_ibm_dsdd_file:
        MVI         A,ERROR_38
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Rename single-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_ibm_sssd_file:
        ;
        ; Get IBM filename of file to rename
        ;
        LDA         input_char
        LXI         D,old_filename
        CALL        IBFIL
        RC
        STA         input_char
        CPI         ','
        JNZ         invalid_input
        ;
        ; Skip whitespaces between deliminator and new filename
        ;
j_scan_for_new_filename:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          j_scan_for_new_filename
        ;
        ; Get new filename and verify end of command line arguments
        ;
        LXI         D,new_filename
        CALL        IBFIL
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Scan throug IBM file records to verify new filename does not exist
        ;
        LXI         B,0*DISK_TRACK + 8*DISK_SECTOR
j_scan_next_record_for_new_file:
        ;
        ; Read file record
        ;
        LXI         H,BUF2
        LDA         drive_nr
        CALL        DSRAW
        JNC         j_check_if_new_filename
        ;
        ; Deleted sectors are OK, other faults are not
        ;
        CPI         ERROR_20
        JZ          j_is_not_new_file
        STC
        RET

j_check_if_new_filename:
        ;
        ; Compare filename
        ;
        LXI         D,new_filename
        CALL        compare_ibm_filename
        JNZ         j_is_not_new_file
        ;
        ; New filename found, abort rename
        ;
        LXI         D,new_filename
        CALL        print_ibm_filename
        JMP         file_exists

j_is_not_new_file:
        ;
        ; Advance to next file record, checking for end of directory
        ;
        INX         B
        MOV         A,C
        CPI         27
        JC          j_scan_next_record_for_new_file
        ;
        ; Scan throug IBM file records to verify old filename does exist
        ;
        LXI         B,0*DISK_TRACK + 8*DISK_SECTOR
j_scan_next_record_for_old_file:
        ;
        ; Read file record
        ;
        LXI         H,BUF2
        LDA         drive_nr
        CALL        DSRAW
        JNC         j_check_if_old_filename
        ;
        ; Deleted sectors are OK, other faults are not
        ;
        CPI         ERROR_20
        JZ          j_is_not_old_file
        STC
        RET

j_check_if_old_filename:
        ;
        ; Compare filename
        ;
        LXI         D,old_filename
        CALL        compare_ibm_filename
        JZ          j_old_file_found
j_is_not_old_file:
        ;
        ; Advance to next file record, checking for end of directory
        ;
        INX         B
        MOV         A,C
        CPI         27
        JC          j_scan_next_record_for_old_file
        ;
        ; Old file not found, abort rename
        ;
        LXI         D,old_filename
        CALL        print_ibm_filename
        JMP         file_not_found

j_old_file_found:
        ;
        ; Copy new filename into file record of old file
        ;
        PUSH        B
        LXI         D,new_filename
        LXI         H,BUF2+5
        MVI         B,8
copy_ibm_filename_loop:
        LDAX        D
        MOV         M,A
        INX         H
        INX         D
        DCR         B
        JNZ         copy_ibm_filename_loop
        POP         B
        ;
        ; Write changes back to disk
        ;
        LXI         H,BUF2
        LDA         drive_nr
        CALL        DSWAW
        RC
        LXI         D,old_filename
        CALL        print_ibm_filename
        JMP         file_rename_done


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Compare current IBM file record against a filename
        ;
compare_ibm_filename:
        PUSH        H
        PUSH        B
        ;
        ; Replace any NULL-chars of input IBM filename with spaces
        ;
        PUSH        D
        MVI         B,8
prepare_ibm_filename_loop:
        LDAX        D
        ORA         A
        JNZ         ibm_filename_char_ready
        MVI         A,' '
        STAX        D
ibm_filename_char_ready:
        INX         D
        DCR         B
        JNZ         prepare_ibm_filename_loop
        POP         D
        ;
        ; Compare input IBM filename against filename in IBM file record
        ;
        MVI         B,8
        LXI         H,BUF2+5
compare_next_ibm_filename_char:
        LDAX        D
        CMP         M
        JNZ         compare_ibm_filename_done
        INX         H
        INX         D
        DCR         B
        JNZ         compare_next_ibm_filename_char
compare_ibm_filename_done:
        POP         B
        POP         H
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

new_tos_file_exists:
        LXI         D,new_filename
        CALL        print_filename
file_exists:
        LXI         D,exists_str
        JMP         print_and_quit


;//////////////////////////////////////

old_tos_file_not_found:
        LXI         D,old_filename
        CALL        print_filename
file_not_found:
        LXI         D,not_found_str
        JMP         print_and_quit


;//////////////////////////////////////

        ;
        ; Print final status and quit after successful rename
        ;
tos_file_rename_done:
        LXI         D,old_filename
        CALL        print_filename
file_rename_done:
        LXI         D,renamed_str


;//////////////////////////////////////


        ;
        ; Print status message, cleanup, and quit
        ;
print_and_quit:
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Flush remaining command line arguments before exiting
        ;
        LDA         input_char
flush_next_char:
        CPI         CR
        RZ
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        JMP         flush_next_char


;//////////////////////////////////////

invalid_drive:
        LXI         D,invalid_drive_str
        JMP         print_and_quit


;//////////////////////////////////////

invalid_input:
        LXI         D,invalid_args_str
        JMP         print_and_quit


;//////////////////////////////////////

old_file_protected:
        LXI         D,old_filename
        CALL        print_filename
        LXI         D,protected_str
        JMP         print_and_quit


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines
;//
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

        ;
        ; Print full filename
        ;
print_filename:
        ;
        ; Print file designator
        ;
        PUSH        D
        LHLD        CO_FCB
        LXI         D,drive_designator_str
        CALL        PUTSTR
        POP         D
        ;
        ; print first part of filename
        ;
        MVI         B,6
print_file_name:
        LDAX        D
        ORA         A
        JZ          dont_pad_filename_tail
        CALL        OUTCHAR
        RC
        INX         D
        DCR         B
        JNZ         print_file_name
dont_pad_filename_tail:
        ;
        ; Skip unused parts of filename space
        ;
        MOV         C,B
        MOV         L,B
        MVI         H,000H
        DAD         D
        XCHG
        LHLD        CO_FCB
        ;
        ; Skip extra NULL-chars in TOS-II filename
        ;
        LDA         drive_designator_str + 1
        CPI         'D'
        JNZ         ready_to_print_file_ext
        INX         D
        INX         D
ready_to_print_file_ext:
        ;
        ; Check if a filename extension is present at all
        ;
        MVI         B,3
        LDAX        D
        ORA         A
        JZ          file_extension_done
        ;
        ; Print filename extension
        ;
        MVI         A,'.'
        CALL        OUTCHAR
        RC
print_next_file_ext_char:
        LDAX        D
        ORA         A
        JZ          file_extension_done
        CALL        OUTCHAR
        RC
        ;
        ; Advance to next filename extension character
        ;
        INX         D
        DCR         B
        JNZ         print_next_file_ext_char
file_extension_done:
        ;
        ; Pad out the rest of the filename print with spaces
        ;
        MOV         A,C
        ADD         B
        INR         A
        MOV         B,A
pad_filename_print_loop:
        MVI         A,' '
        CALL        OUTCHAR
        RC
        DCR         B
        JNZ         pad_filename_print_loop
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print filename of IBM-3740 file
        ;
print_ibm_filename:
        ;
        ; Print drive designator string
        ;
        PUSH        D
        LHLD        CO_FCB
        LXI         D,drive_designator_str
        CALL        PUTSTR
        POP         D
        ;
        ; Print IBM filename
        ;
        MVI         B,8
print_next_ibm_filename_char:
        LDAX        D
        CALL        OUTCHAR
        RC
        INX         D
        DCR         B
        JNZ         print_next_ibm_filename_char
        MVI         A,' '
        CALL        OUTCHAR
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings
;//
;//////////////////////////////////////////////////////////////////////////////

not_found_str:
        DB          'NOT FOUND',CR
renamed_str:
        DB          'RENAMED',CR
protected_str:
        DB          'PROTECTED',CR
exists_str:
        DB          'EXISTS',CR
invalid_drive_str:
        DB          'IMPROPER UNIT SPECIFICATION',CR
invalid_args_str:
        DB          'IMPROPER PARAMETER LIST',CR
