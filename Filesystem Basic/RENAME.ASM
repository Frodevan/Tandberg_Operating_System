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
;//             2.0b: Entry at 0x2800
;//
;//                 -> Uses TOS-II API for most IO and file handling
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

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR
RENAME      EQU     0FE2DH      ; Rename TOS-II file
GETFNAME    EQU     0FE42H      ; Input TOS-II filename
PUTFNAME    EQU     0FE45H      ; Output TOS-II filename
DEVDRV_LD   EQU     0FE48H      ; Load TOS-II device-driver
UPCHAR      EQU     0FE54H      ; Convert single character to uppercase

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer

;
; TOS-II system data
;
APP_DEVDRV  EQU     0FF30H      ; Application-level device-driver entry

;
; TOS Errors
;
ERROR_0A    EQU     00AH        ; NAME NOT IN DIRECTORY
ERROR_11    EQU     011H        ; IMPROPER UNIT SPECIFICATION
ERROR_14    EQU     014H        ; FILE PROTECTED
ERROR_26    EQU     026H        ; IMPROPER PARAMETER OR PARAMETER STRING
ERROR_58    EQU     058H        ; NEW NAME ALREADY EXISTS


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
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
        ;
        ; Scan for first character of mandatory command line argument
        ;
        XRA         A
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
        CALL        UPCHAR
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
        CPI         10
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
        ; Load application driver corresponding to the drive type
        ;
        LDA         drive_designator_str + 1
        MOV         B,A
        LXI         H,APP_DEVDRV
        CALL        DEVDRV_LD
        JC          flush_input_and_quit
        LHLD        device_driver_entry_ptr
        PCHL


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

new_file_exists:
        LXI         H,new_filename
        LDA         drive_designator_str+1
        MOV         B,A
        LDA         drive_nr
        CALL        PUTFNAME
        LXI         D,exists_str
        JMP         print_and_quit


;//////////////////////////////////////

old_file_not_found:
        LXI         H,old_filename
        LDA         drive_designator_str+1
        MOV         B,A
        LDA         drive_nr
        CALL        PUTFNAME
        LXI         D,not_found_str
        JMP         print_and_quit


;//////////////////////////////////////

old_file_protected:
        LXI         H,old_filename
        LDA         drive_designator_str+1
        MOV         B,A
        LDA         drive_nr
        CALL        PUTFNAME
        LXI         D,protected_str
        JMP         print_and_quit


;//////////////////////////////////////

invalid_drive:
        MVI         A,ERROR_11
        STC
        JMP         flush_input_and_quit


;//////////////////////////////////////

invalid_input:
        MVI         A,ERROR_26
        STC
        JMP         flush_input_and_quit


;//////////////////////////////////////

        ;
        ; Print final status and quit after successful rename
        ;
file_rename_done:
        LXI         H,old_filename
        LDA         drive_designator_str+1
        MOV         B,A
        LDA         drive_nr
        CALL        PUTFNAME
        LXI         D,renamed_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        LXI         H,new_filename
        LDA         drive_nr
        CALL        PUTFNAME
        LXI         D,newline_str


;//////////////////////////////////////

        ;
        ; Print status message, cleanup, and quit
        ;
print_and_quit:
        LHLD        CO_FCB
        CALL        PUT
        RC
flush_input_and_quit:
        ;
        ; Flush remaining command line arguments before exiting
        ;
        PUSH        PSW
        LDA         input_char
flush_next_char:
        CPI         CR
        JZ          flush_done
        LHLD        CI_FCB
        CALL        INCHAR
        JNC         flush_next_char
flush_done:
        POP         PSW
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Rename double-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_tos_dsdd_file:
        ;
        ; Validate drive number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Get filename for TOS-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        MVI         B,'D'
        CALL        GETFNAME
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
        MVI         B,'D'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Attempt to rename file
        ;
        LXI         H,old_filename
        LXI         D,new_filename
        LDA         drive_nr
        MVI         B,'D'
        CALL        RENAME
        JNC         file_rename_done
        ;
        ; Determine reason for rename failure
        ;
        CPI         ERROR_0A
        JZ          old_file_not_found
        CPI         ERROR_14
        JZ          old_file_protected
        CPI         ERROR_58
        JZ          new_file_exists
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Rename double-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_ibm_dsdd_file:
        ;
        ; Validate drive number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Get filename for TOS-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        MVI         B,'I'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         ','
        JNZ         invalid_input
        ;
        ; Skip whitespaces between deliminator and new filename
        ;
i_scan_for_new_filename:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          i_scan_for_new_filename
        ;
        ; Get new filename and verify end of command line arguments
        ;
        LXI         D,new_filename
        MVI         B,'I'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Attempt to rename file
        ;
        LXI         H,old_filename
        LXI         D,new_filename
        LDA         drive_nr
        MVI         B,'I'
        CALL        RENAME
        JNC         file_rename_done
        ;
        ; Determine reason for rename failure
        ;
        CPI         ERROR_0A
        JZ          old_file_not_found
        CPI         ERROR_58
        JZ          new_file_exists
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Rename single-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_tos_sssd_file:
        ;
        ; Validate drive number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Get filename for TOS-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        MVI         B,'F'
        CALL        GETFNAME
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
        MVI         B,'F'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Attempt to rename file
        ;
        LXI         H,old_filename
        LXI         D,new_filename
        LDA         drive_nr
        MVI         B,'F'
        CALL        RENAME
        JNC         file_rename_done
        ;
        ; Determine reason for rename failure
        ;
        CPI         ERROR_0A
        JZ          old_file_not_found
        CPI         ERROR_14
        JZ          old_file_protected
        CPI         ERROR_58
        JZ          new_file_exists
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Rename single-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

rename_ibm_sssd_file:
        ;
        ; Validate drive number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Get filename for TOS-formatted disk
        ;
        LDA         input_char
        LXI         D,old_filename
        MVI         B,'J'
        CALL        GETFNAME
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
        MVI         B,'J'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JNZ         invalid_input
        ;
        ; Attempt to rename file
        ;
        LXI         H,old_filename
        LXI         D,new_filename
        LDA         drive_nr
        MVI         B,'J'
        CALL        RENAME
        JNC         file_rename_done
        ;
        ; Determine reason for rename failure
        ;
        CPI         ERROR_0A
        JZ          old_file_not_found
        CPI         ERROR_58
        JZ          new_file_exists
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings and data
;//
;//////////////////////////////////////////////////////////////////////////////

not_found_str:
        DB          'NOT FOUND',CR
renamed_str:
        DB          'RENAMED TO ',CR
protected_str:
        DB          'PROTECTED',CR
exists_str:
        DB          'EXISTS',CR
newline_str:
        DB          CR

app_device_drivers:
        DB          'D'
        DB          003H
        DW          rename_tos_dsdd_file
        DB          'F'
        DB          003H
        DW          rename_tos_sssd_file
        DB          'I'
        DB          002H
        DW          rename_ibm_dsdd_file
        DB          'J'
        DB          002H
        DW          rename_ibm_sssd_file
        DB          NULL

drive_nr:
        DB          0
input_char:
        DB          NULL

drive_designator_str:
        DB          ':D0:',CR

old_filename:
        DS          9
new_filename:
        DS          9


;//////////////////////////////////////////////////////////////////////////////
;//
;//     TOS-II application-level device driver entry
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         APP_DEVDRV
        DW          app_device_drivers
        DW          4
device_driver_drive_type:
        DS          1
device_driver_flags:
        DS          1
device_driver_entry_ptr:
        DS          2
