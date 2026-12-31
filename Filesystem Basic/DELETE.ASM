;//////////////////////////////////////////////////////////////////////////////
;//
;//     DELETE - Delete files and aliases
;//
;//         Extra parameters:
;//
;//             $[:<Tn>:]<filename>[,[:<Tn>:]<filename>[,[:<Tn>:]<filename>[...]]]
;//
;//                 Tn          Drive type and number, default :D0:
;//                 filename    File to delete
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
;//         This tool is used to delete files and aliases. If an alias is deleted,
;//         the file data will still be accessible through the original file and
;//         any eventual other aliases.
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
;//             1.5a: Entry at 0xC000
;//
;//                 -> Adds support for A and I drive types
;//                 -> Major rewrite in code for parsing and storing drive type
;//                 -> Fixes file-extension deliminer bug from v1.2
;//                 -> Fixes the v1.2 mapfile bug
;//                 -> Flushes excess input on exit
;//
;//             1.5b: Entry at 0xC111
;//
;//                 -> Recognizes B and J as valid drive types
;//                 -> Introduces a bug where drive types B and J are reported to
;//                    the user as type A and I respectively
;//
;//             1.6a: Entry at 0xC0AD
;//
;//                 -> Reverts all changes from v1.5b
;//                 -> Version ID written to 0x2700
;//
;//             1.6b: Entry at 0xC0AD
;//
;//                 -> Re-introduces support for the B and J drive types without
;//                    the bug in v1.5b
;//
;//             2.0a: Entry at 0x292D
;//
;//                 -> Removes support for tape drive
;//                 -> Adds support for double-sided drive types, allthough double-
;//                    sided IBM format is recognized but not implemented
;//                 -> Changes default drive to :D0:
;//
;//             2.0b: Entry at 0x2800
;//
;//                 -> Uses TOS-II API for most IO and file handling
;//                 -> Adds routine for IBM double-sided drive type
;//                 -> Introduces a bug where the filename may not be printed right
;//                    when deleting from double-sided IBM disks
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
DSRDW       EQU     00073H      ; Read from disk with wait
DSWRW       EQU     00076H      ; Write to disk with wait
DSDLW       EQU     00079H      ; Write deleted to disk with wait
DSRAW       EQU     0007CH      ; Read from disk with wait and translate EBCDIC to ASCII
DSWAW       EQU     0007FH      ; Translate ASCII to EBCDIC and write to disk with wait
LOCDIR      EQU     00085H      ; Look up filetable entry of filename on disk
DDSRDW      EQU     00097H      ; Read from double-sided disk with wait
DDSWRW      EQU     0009AH      ; Write to double-sided disk with wait
DLOCDIR     EQU     000CDH      ; Look up filetable entry of filename on double-sided disk

;
; XMON and TOS system data
;
BUF2        EQU     02600H      ; Sector data of last filesystem operation
SIGNATURE   EQU     02700H      ; Program signature
SSWITCH     EQU     0272CH      ; TOS system switch
TRK         EQU     02731H      ; Pointer to block address of next directory data block
MAP1        EQU     02739H      ; Block address of first half of mapfile data
MAP2        EQU     0273BH      ; Block address of last half of mapfile data

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
OUTCHAR     EQU     0FD0CH      ; Output single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR
DFILENAME   EQU     0FDBBH      ; Input TOS filename for double-sided disk
DRELN       EQU     0FDBEH      ; Release next N blocks from linking block on double-sided disk
DRELBLK     EQU     0FDC1H      ; Release a single block on current double-sided disk
FILENAME    EQU     0FDCDH      ; Input TOS filename
IBFIL       EQU     0FDD0H      ; Input IBM-3740 filename
RELN        EQU     0FDD3H      ; Release next N blocks from linking block
RELBLK      EQU     0FDD6H      ; Release a single block on current Intel disk
DELETE      EQU     0FE2AH      ; Delete TOS-II file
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
ERROR_0F    EQU     00FH        ; VOLUME MAP MISSING
ERROR_11    EQU     011H        ; IMPROPER UNIT SPECIFICATION
ERROR_14    EQU     014H        ; FILE PROTECTED
ERROR_20    EQU     020H        ; DELETED DATA RECORD
ERROR_26    EQU     026H        ; IMPROPER PARAMETER OR PARAMETER STRING
ERROR_38    EQU     038H        ; ROUTINE NOT AVAILABLE
ERROR_5B    EQU     05BH        ; IMPROPER VOLUME FORMAT


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'DELETE'
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
beginning:
        ;
        ; Reset drive number assume drive :F0: default
        ;
        SUB         A
        STA         drive_nr
        ;
        ; Ignore leading whitespace
        ;
prune_leading_spaces_loop:
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        CPI         ' '
        JZ          prune_leading_spaces_loop
        ;
        ; Expect some arguments
        ;
        CPI         CR
        RZ
        STA         input_char
        ;
        ; Check for custom drive designator specified, and set up drive type
        ;
        CPI         ':'
        JNZ         drive_set
        CALL        INCHAR
        RC
        CALL        UPCHAR
        STA         input_char
        STA         drive_designator+1
        ;
        ; Parse drive number
        ;
        CALL        INCHAR
        RC
        STA         input_char
        SUI         '0'
        JM          invalid_drive
        CPI         9+1
        JP          invalid_drive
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
        LDA         drive_designator+1
        MOV         B,A
        LXI         H,APP_DEVDRV
        CALL        DEVDRV_LD
        RC
        LHLD        device_driver_entry_ptr
        PCHL


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

file_not_found:
        LXI         D,not_found_str
        JMP         file_done


;//////////////////////////////////////

file_deleted:
        LXI         D,deleted_str
        JMP         file_done


;//////////////////////////////////////

protected_file:
        LXI         D,protected_str
file_done:
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Go delete next file if more
        ;
        LDA         input_char
        CPI         ','
        JZ          beginning
        ANA         A
        JMP         flush_input_and_quit


;//////////////////////////////////////

invalid_drive:
        MVI         A,ERROR_11
        STC
        JMP         flush_input_and_quit


;//////////////////////////////////////

invalid_input:
        MVI         A,ERROR_26
        STC
flush_input_and_quit:
        ;
        ; Flush remaining input before ending program
        ;
        PUSH        PSW
        LDA         input_char
flush_input:
        CPI         CR
        JZ          input_flushed
        LHLD        CI_FCB
        CALL        INCHAR
        JNC         flush_input
input_flushed:
        POP         PSW
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Double-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

delete_tos_dsdd_file:
        ;
        ; Verify that the current drive is a valid number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Parse filename, and following line end or deliminer
        ;
        LDA         input_char
        LXI         D,filename_str
        MVI         B,'D'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JZ          d_valid_filename_input
        CPI         ','
        JNZ         invalid_input
d_valid_filename_input:
        ;
        ; Print full filename with drive designator
        ;
        LDA         drive_nr
        MVI         B,'D'
        LXI         H,filename_str
        CALL        PUTFNAME
        RC
        ;
        ; Detele file
        ;
        LDA         drive_nr
        MVI         B,'D'
        LXI         H,filename_str
        CALL        DELETE
        JNC         file_deleted
        CPI         ERROR_0A
        JZ          file_not_found
        CPI         ERROR_14
        JZ          protected_file
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Double-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

delete_ibm_dsdd_file:
        ;
        ; Verify that the current drive is a valid number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Parse filename, and following line end or deliminer
        ;
        LDA         input_char
        LXI         D,filename_str
        MVI         B,'I'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JZ          i_valid_filename_input
        CPI         ','
        JNZ         invalid_input
i_valid_filename_input:
        ;
        ; Print full filename with drive designator
        ;
        LXI         D,filename_str
        MVI         B,'I'
        LDA         drive_nr
        CALL        PUTFNAME
        RC
        ;
        ; Detele file
        ;
        LXI         H,filename_str
        MVI         B,'I'
        LDA         drive_nr
        CALL        DELETE
        JNC         file_deleted
        CPI         ERROR_0A
        JZ          file_not_found
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Single-sided TOS disk file
;//
;//////////////////////////////////////////////////////////////////////////////

delete_tos_sssd_file:
        ;
        ; Verify that the current drive is a valid number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Parse filename, and following line end or deliminer
        ;
        LDA         input_char
        LXI         D,filename_str
        MVI         B,'F'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JZ          f_valid_filename_input
        CPI         ','
        JNZ         invalid_input
f_valid_filename_input:
        ;
        ; Print full filename with drive designator
        ;
        LXI         H,filename_str
        MVI         B,'F'
        LDA         drive_nr
        CALL        PUTFNAME
        RC
        ;
        ; Detele file
        ;
        LXI         H,filename_str
        MVI         B,'F'
        LDA         drive_nr
        CALL        DELETE
        JNC         file_deleted
        CPI         ERROR_0A
        JZ          file_not_found
        CPI         ERROR_14
        JZ          protected_file
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Single-sided IBM disk file
;//
;//////////////////////////////////////////////////////////////////////////////

delete_ibm_sssd_file:
        ;
        ; Verify that the current drive is a valid number
        ;
        LDA         drive_nr
        CPI         4
        JNC         invalid_drive
        ;
        ; Parse filename, and following line end or deliminer
        ;
        LDA         input_char
        LXI         D,filename_str
        MVI         B,'J'
        CALL        GETFNAME
        RC
        STA         input_char
        CPI         CR
        JZ          j_valid_filename_input
        CPI         ','
        JNZ         invalid_input
j_valid_filename_input:
        ;
        ; Print full filename with drive designator
        ;
        LXI         D,filename_str
        MVI         B,'J'
        LDA         drive_nr
        CALL        PUTFNAME
        RC
        ;
        ; Detele file
        ;
        LXI         H,filename_str
        MVI         B,'J'
        LDA         drive_nr
        CALL        DELETE
        JNC         file_deleted
        CPI         ERROR_0A
        JZ          file_not_found
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings and data
;//
;//////////////////////////////////////////////////////////////////////////////

not_found_str:
        DB          'NOT FOUND',CR
deleted_str:
        DB          'DELETED',CR
protected_str:
        DB          'PROTECTED',CR

app_device_drivers:
        DB          'D'
        DB          003H
        DW          delete_tos_dsdd_file
        DB          'F'
        DB          003H
        DW          delete_tos_sssd_file
        DB          'I'
        DB          002H
        DW          delete_ibm_dsdd_file
        DB          'J'
        DB          002H
        DW          delete_ibm_sssd_file
        DB          NULL

drive_nr:
        DB          0
input_char:
        DB          NULL

drive_designator:
        DB          ':D0:',CR
filename_str:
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
