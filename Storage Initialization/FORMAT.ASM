;//////////////////////////////////////////////////////////////////////////////
;//
;//     FORMAT - Initialize new TOS filesystem (soft-formating)
;//
;//         Extra parameters:
;//
;//             $[:<Tn>:][<labelname>[,S]][,I[,<interleave>]]
;//             $[:<Tn>:]<labelname>,L
;//
;//                 Tn          Drive type and number to format, default :D0:
;//                 labelname   Label of new disk
;//                 S           Make bootable TOS system disk/tape switch
;//                 L           Only change label and nothing else
;//                 I           Initialize disk from scratch before format
;//                 interleave  Sector interleave factor (1-26, default 1)
;//
;//                 Drive type T:
;//                     D       Floppy, TOS double-sided double-density
;//                     F       Floppy, TOS single-sided single-density
;//
;//                 Drive number n:
;//                     0-9
;//
;//
;//         This program writes a fresh TOS file system to a floppy-disk. In the
;//         process, any old files saved onto the device will be erased. By default
;//         this is not a deep 'low-level' format, just a quick-format where the
;//         file-system is reset to a blank state, unless FORMAT has been run with
;//         the I argument set.
;//
;//         If the S argument is given, any system files from the same drive FORMAT
;//         was run from will be copied over to the newly formatted disk, keeping
;//         all of their file attributes intact.
;//
;//         Should the L argument be given, only the label will be changed of the
;//         medium in the specified drive. This assumes that there is already a
;//         valid TOS file system on the disk or tape.
;//
;//         NOTE: It is not possible to use the drive which is being formatted as
;//               the source drive for the system-files when bootable system-media
;//               is made. As such, it is impossible to use the S argument on
;//               machines with only a single drive of any type.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC000
;//
;//                 -> First version I have
;//                 -> Has a bug where the contents of ISIS.MAP and ISIS.ERR is not
;//                    prepared on disk if the S command line argument is used
;//                 -> Only has skeleton-code for parsing the system attribute in a
;//                    directory instead of code to actually transfer the system
;//
;//             1.5a: Entry at 0xC000
;//
;//                 -> Optimizes parsing of drive type
;//                 -> Gets system drive from command line buffer instead of
;//                    blindly assuming :F0: to be the system disk
;//                 -> Replaces the skeleton-code from v1.2 with working code that
;//                    transfers the system
;//                 -> Adds the S command line argument for drive type M
;//                 -> Flushes excess input on exit
;//                 -> Fixes the map/message-file preparation bug from v1.2
;//                 -> Has a bug where the drive-requirements for the S argument
;//                    is only being checked if a floppy disk is being formatted
;//
;//             1.5b: Entry at 0xC261
;//
;//                 -> Based on v1.5a
;//                 -> Adds a message-entry in ISIS.ERR related to B and J files.
;//                    However, this remains in the unused portion of the template,
;//                    and is as such never actually written to disk.
;//
;//             1.6: Entry at 0xC261
;//
;//                 -> Version ID written to 0x2700
;//                 -> Leaves out two unused sectors of extra error-messages in
;//                    the internal datastructure of ISIS.ERR, as these sectors
;//                    were never written to disk anyways
;//                 -> All error-messages in ISIS.ERR are now left-adjusted, to
;//                    ensure all defined messages now look alike
;//
;//             1.7a: Entry at 0xC279
;//
;//                 -> Adds the L command line argument
;//                 -> Skips system-files with the X (Direct-Access) attribute set,
;//                    when copying system from floppy disk
;//                 -> Introduces a bug that the X attribute is not chcked when
;//                    copying the system from tape
;//                 -> Copied system-file names are printed to CO
;//                 -> System-files are copied buffered instead of byte-by-byte,
;//                    using the TOS define for start of RAM
;//                 -> Defines the three previously unused error-messages in the
;//                    ISIS.ERR file
;//                 -> Introduces a bug where the S argument drive-requirement is
;//                    checked on floppy, even when that argument is not applied.
;//                 -> Introduces a bug where the buffer size is calculated to be
;//                    the negative number of bytes free, not the positive
;//                 -> Introduces a bug where operation aborted status won't be
;//                    printed if opening directory file fails before system copy
;//                    from a floppy disk
;//
;//             1.7b: Entry at 0xBC79
;//
;//                 -> Fixes the S argument drive-check bug from v1.7a
;//
;//             2.0a: Entry at 0x3147
;//
;//                 -> Get system drive from TOS-II rather than command line
;//                 -> Fixes buffer-size bug from v1.7a
;//                 -> Adds support for double-sided disk type D
;//                 -> Fixes the buffer-size calculation bug from v1.7a
;//                 -> Introduces a bug where the confirmation prompt will be shown
;//                    when only changing the label of a double-sided disk
;//
;//             2.0b: Entry at 0x2800
;//
;//                 -> Incorporates the functionality from INIT/INITD
;//                 -> Most operations will now prompt for a retry
;//                 -> Uses TOS-II API for most IO and file handling
;//                 -> Introduces a bug where the interleave factor of 0 is
;//                    accepted
;//                 -> Introduces a bug where interleave factors greater than one
;//                    results in an interleave of one more than specified
;//                 -> Introduces a bug where the track data-buffer is 519 bytes
;//                    too small for double-density initialization, leading to
;//                    readback verified data being written to the end of the track
;//                    should verification fail and the write retried
;//                 -> Introduces a bug where the signature has a 8+3 character tag
;//                    rather than the expected 6+3 character tag.
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; Constants
;
NOT         EQU     255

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
DISK_HEAD_1 EQU	    080H        ; Floppy disk sector number mask for disk head 1

;
; XMON system calls
;
DCALW       EQU     00070H      ; Reset disk drive with wait
DSRDW       EQU     00073H      ; Read from disk with wait
DSWRW       EQU     00076H      ; Write to disk with wait
LOCDIR      EQU     00085H      ; Look up filetable entry of filename on disk
DDSRDW      EQU     00097H      ; Read from double-sided disk with wait
DDSWRW      EQU     0009AH      ; Write to double-sided disk with wait
DSWTW       EQU     000F1H      ; Format track on single-sided single-density disk
DDSWTW      EQU     000F7H      ; Format track on double-sided double-density disk

;
; XMON and TOS system data
;
SIGNATURE   EQU     02700H      ; Program signature
BUFLIM      EQU     0272EH      ; Lowest address of current TOS buffers

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
GET         EQU     0FD0FH      ; Input string, inclusive CR
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR
NEXTFILE    EQU     0FE27H      ; Get next file on drive
PUTFNAME    EQU     0FE45H      ; Output TOS-II filename
DEVDRV_LD   EQU     0FE48H      ; Load TOS-II device-driver
DEVDRV_FN   EQU     0FE4BH      ; Get TOS-II pointer to devive-driver function call
UPCHAR      EQU     0FE54H      ; Convert single character to uppercase
LDIG        EQU     0FE5DH      ; Check if character is alphanumeric
FILLSTR     EQU     0FE84H      ; Fill buffer with value
COPYSTR     EQU     0FE87H      ; Copy from one buffer to another
LD_FILEDATA EQU     0FE8DH      ; Load filedata from storage to buffer
ST_FILEDATA EQU     0FE90H      ; Store filedata from buffer to storage

;
; TOS constants
;
DEV_CI_PTR  EQU     0FDF6H      ; Reference to console input device file

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer

;
; TOS-II system data
;
DEFDRV_TYPE EQU     0FF62H      ; Default drive type

;
; TOS Errors
;
ERROR_01    EQU     001H        ; SECTOR MISSING
ERROR_02    EQU     002H        ; CRC ERROR
ERROR_03    EQU     003H        ; TIMING ERROR READ/WRITE XFER
ERROR_04    EQU     004H        ; NO ADDRESS MARK
ERROR_05    EQU     005H        ; DISKETTE OPERATION TIMEOUT
ERROR_06    EQU     006H        ; TIMING ERROR IN READ OPERATION
ERROR_20    EQU     020H        ; DELETED DATA RECORD
ERROR_26    EQU     026H        ; IMPROPER PARAMETER OR PARAMETER STRING
ERROR_38    EQU     038H        ; ROUTINE NOT AVAILABLE

;
; TOS file attributes
;
ATTR_NONE   EQU     000H        ; Normal file
ATTR_I      EQU     001H        ; Invisible file
ATTR_S      EQU     002H        ; System file
ATTR_X      EQU     040H        ; Direct-access file
ATTR_F      EQU     080H        ; Format file

;
; TOS-II file attributes byte 1
;
ATTR_S_DSDD EQU     004H        ; System file
ATTR_X_DSDD EQU     080H        ; Direct-access file

;
; TOS-II file attributes byte 3
;
ATTR_F_DSDD EQU     020H        ; Format file

;
; File data transport block variables
;
FDT_MODE    EQU     000H        ; File data transfer mode
FDT_BUFPTR  EQU     001H        ; Pointer to file data buffer
FDT_BUFLEN  EQU     005H        ; Length of file data buffer
FDT_BUFIDX  EQU     007H        ; File data buffer index
FDT_LNKPTR  EQU     009H        ; Pointer to floppy-device linking block buffer
FDT_ATTRIBS EQU     011H        ; Attributes of file

;
; FDTB mode flags
;
TM_CLOSE_NX EQU     004H        ; Close output file of file data transport next call
TM_EOF_NEXT EQU     008H        ; Can detect End of File flag

;
; TOS-II system data
;
APP_DEVDRV  EQU     0FF30H      ; Application-level device-driver entry
SYS_DEVDRV  EQU     0FF40H      ; System-level device-driver entry
FILE_DEVDRV EQU     0FF50H      ; File-access device-driver entry

;
; TOS-II Device-drivers
;
DD_SELECTED EQU     004H        ; Offset to selected device-driver entry
DD_DRVTYPE  EQU     000H        ; Offset to device-driver drive type
DD_POINTER  EQU     002H        ; Offset to device-driver entry pointer

;
; TOS-II Device-driver classes
;
DD_CL_I_FMT EQU     001H        ; Information class for format

;
; TOS-II Device-driver information class for format
;
DDIF_BLKLEN EQU     000H        ; Blocklength

;
; Command line argument options
;
OPT_NONE    EQU     000H        ; No options selected
OPT_INIT    EQU     001H        ; Initialize disk flag
OPT_FORMAT  EQU     002H        ; Format disk flag
OPT_SYSTEM  EQU     004H        ; Transfer system flag
OPT_LABEL   EQU     008H        ; Update label flag
OPT_STARTED EQU     080H        ; Operations have started, initial prompt done


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'FORMAT',NULL,NULL
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
        ;
        ; Print welcome message
        ;
        LXI         D,welcome_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Save stack pointer for breaking out of program from subrioutines
        ;
        LXI         H,00000H
        DAD         SP
        SHLD        sp_backup
        ;
        ; Set default disk drive to drive 0, as well as defaut system drive
        ;
        LDA         DEFDRV_TYPE
        STA         drive_type
        XRA         A
        STA         sys_drive_number
        STA         drive_number
        LDA         SYS_DEVDRV + DD_SELECTED + DD_DRVTYPE
        STA         sys_drive_type
        ;
        ; Parse drive designator from command line args, if any
        ;
        LXI         D,data_buffer
        LHLD        CI_FCB
        CALL        GET
        RC
        LXI         H,data_buffer
        CALL        get_next_args_char
        CPI         ':'
        JNZ         drive_set
        INX         H
        MOV         A,M
        CALL        UPCHAR
        STA         drive_type
        INX         H
        MOV         A,M
        SUI         '0'
        JC          invalid_drive
        CPI         10
        JNC         invalid_drive
        STA         drive_number
        INX         H
        MOV         A,M
        CPI         ':'
        JNZ         invalid_drive
        INX         H
drive_set:
        SHLD        args_str_char_ptr
        ;
        ; Verify the drive type and take action accordingly
        ;
        LDA         drive_type
        MOV         B,A
        LXI         H,APP_DEVDRV
        CALL        DEVDRV_LD
        RC
        LHLD        APP_DEVDRV + DD_SELECTED + DD_POINTER
        PCHL


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

quit_program:
        ANA         A
quit_program_with_status:
        LHLD        sp_backup
        SPHL
        RET


;//////////////////////////////////////

invalid_drive:
        MVI         A,ERROR_26
        STC
        JMP         quit_program_with_status


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines: Main program
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Prompt user for a 1-character response
        ;
get_prompt_input:
        ;
        ; Get first character and convert to uppercase
        ;
        LHLD        DEV_CI_PTR
        CALL        INCHAR
        JC          quit_program_with_status
        CPI         CR
        RZ
        CALL        UPCHAR
        ;
        ; Prune any remaining input
        ;
        PUSH        B
        MOV         B,A
prune_excess_prompt_input_loop:
        CALL        INCHAR
        JC          quit_program_with_status
        CPI         CR
        JNZ         prune_excess_prompt_input_loop
        MOV         A,B
        POP         B
        ANA         A
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Get the next non-space character from the cli arguments string
        ;
get_next_args_char:
        MOV         A,M
        CPI         ' '
        RNZ
        INX         H
        JMP         get_next_args_char


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Unpack a RLE pattern pointed to by HL and append to buffer at DE
        ;
unpack_pattern_to_buffer:
        PUSH        B
        PUSH        H
        ;
        ; Get number of RLE segments
        ;
        MOV         C,M
unpack_pattern_segment:
        ;
        ; Get byte count and byte pattern
        ;
        INX         H
        MOV         A,M
        INX         H
        MOV         B,M
        ;
        ; Skip pattern if count is zero
        ;
        ANA         A
        JZ          pattern_segment_done
        ;
        ; Add the given number of the byte to buffer
        ;
        XCHG
add_pattern_segment:
        MOV         M,B
        INX         H
        DCR         A
        JNZ         add_pattern_segment
        XCHG
pattern_segment_done:
        ;
        ; Advance to the next byte-pattern
        ;
        DCR         C
        JNZ         unpack_pattern_segment
        POP         H
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Double-sided TOS disk entry
;//
;//////////////////////////////////////////////////////////////////////////////

dsdd_disk_entry:
        ;
        ; Set default options
        ;
        MVI         A,001H
        STA         interleave_factor
        STA         interleave_factor_bcd
        MVI         C,OPT_FORMAT
        ;
        ; Check if format- or disk-init related arguments have been provided
        ;
        LHLD        args_str_char_ptr
        MOV         A,M
        CPI         CR
        JZ          d_start_operations
        CPI         ','
        JZ          d_parse_disk_init_options


;//////////////////////////////////////

        ;
        ; Options related to disk formatting
        ; Retrieve label-name from argument string
        ;
        MOV         A,M
        CALL        LDIG
        JC          invalid_drive
        LXI         D,tos_name_str
        MVI         B,6
d_get_label_name_loop:
        STAX        D
        INX         H
        INX         D
        DCR         B
        JZ          d_label_name_ready
        MOV         A,M
        CALL        LDIG
        JNC         d_get_label_name_loop
d_label_name_ready:
        MOV         A,M
        CPI         '.'
        JNZ         d_label_ready
        INX         H
        MOV         A,M
        CALL        LDIG
        JC          invalid_drive
        LXI         D,tos_name_str+8
        MVI         B,3
d_get_label_ext_loop:
        STAX        D
        INX         H
        INX         D
        DCR         B
        JZ          d_label_ready
        MOV         A,M
        CALL        LDIG
        JNC         d_get_label_ext_loop
d_label_ready:
        ;
        ; Expect an additional command line option switch after label name
        ;
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          d_options_ready
        CPI         ','
        JNZ         invalid_drive
        ;
        ; Check the particular command line switch, don't format if L only
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CALL        UPCHAR
        CPI         'L'
        JZ          d_add_update_label_option
        PUSH        PSW
        MOV         A,C
        ORI         OPT_FORMAT
        MOV         C,A
        POP         PSW
        CPI         'S'
        JZ          d_add_transfer_system_option
        JMP         d_verify_disk_init_option

d_add_update_label_option:
        ;
        ; Add update label flag
        ;
        MOV         A,C
        ORI         OPT_LABEL
        MOV         C,A
        ;
        ; Expect no more arguments after this
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JNZ         invalid_drive
        JMP         d_options_ready

d_add_transfer_system_option:
        ;
        ; Add transfer system flag
        ;
        MOV         A,C
        ORI         OPT_SYSTEM
        MOV         C,A
        ;
        ; Check for more arguments
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          d_options_ready
        CPI         ','
        JNZ         invalid_drive

;//////////////////////////////////////

        ;
        ; Options related to disk initialization
        ;
d_parse_disk_init_options:
        ;
        ; Get first character of disk-initialize arguments
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CALL        UPCHAR
d_verify_disk_init_option:
        ;
        ; Expect disk initialization to be explicitly specified
        ;
        CPI         'I'
        JNZ         invalid_drive
        ;
        ; Add inititalize disk flag
        ;
        MOV         A,C
        ORI         OPT_INIT
        MOV         C,A
        ;
        ; Check for interleave option
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          d_options_ready
        CPI         ','
        JNZ         invalid_drive
        ;
        ; Get sector interleave argument as a BCD number
        ;
        MVI         B,000H
        INX         H
        CALL        get_next_args_char
d_parse_next_interleave_digit:
        SUI         '0'
        JC          invalid_drive
        CPI         10
        JNC         invalid_drive
        PUSH        PSW
        MOV         A,B
        RLC
        RLC
        RLC
        RLC
        ANI         0F0H
        MOV         B,A
        POP         PSW
        ORA         B
        MOV         B,A
        INX         H
        MOV         A,M
        CPI         CR
        JNZ         d_parse_next_interleave_digit
        MOV         A,B
        STA         interleave_factor_bcd
        ;
        ; Convert sector interleave from BCD number to binary value
        ;
        MVI         E,0
d_convert_interleave_factor_loop:
        MOV         A,B
        SUI         010H
        JC          d_interleave_factor_ready
        MOV         B,A
        MOV         A,E
        ADI         10
        MOV         E,A
        JMP         d_convert_interleave_factor_loop

d_interleave_factor_ready:
        MOV         A,E
        ADD         B
        STA         interleave_factor


;//////////////////////////////////////

        ;
        ; Store final option flags and begin operation
        ;
d_options_ready:
        MOV         A,C
        STA         option_flags


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Run through all tasks set by command-line options
        ;
d_start_operations:
        LDA         option_flags
        STA         remaining_option_flags
        ;
        ; Run the next pending task
        ;
d_do_next_operation:
        LDA         remaining_option_flags
        MOV         C,A
        ANI         OPT_LABEL
        JNZ         d_update_label
        MOV         A,C
        ANI         OPT_INIT
        JNZ         d_initialize_disk
        MOV         A,C
        ANI         OPT_FORMAT
        JNZ         d_format_disk
        MOV         A,C
        ANI         OPT_SYSTEM
        JNZ         d_transfer_system
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////

d_operation_aborted:
        LXI         D,operation_aborted_str
        JMP         d_operation_done


;//////////////////////////////////////

d_disk_rejected:
        LXI         D,disk_rejected_str


;//////////////////////////////////////

d_operation_done:
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JZ          d_start_operations
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Double-sided TOS disk: Initialize
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Initialization (low-level format) of double-sided disk
        ;
d_initialize_disk:
        ;
        ; Reset disk drive to track zero
        ;
        LDA         drive_number
        CALL        DCALW
        RC
        XRA         A
        STA         track_nr
        ;
        ; Check for interleave factor within range
        ;
        LDA         interleave_factor
        CPI         26
        JNC         invalid_drive
        ;
        ; Start right away if this step follows another operation
        ;
        LDA         option_flags
        ANA         A
        JM          d_start_init
        ORI         OPT_STARTED
        STA         option_flags
        ;
        ; Also start right away if drive formatted is not drive 0
        ;
        LDA         drive_number
        ANA         A
        JNZ         d_start_init
        ;
        ; Otherwise prompt user to start
        ;
        LXI         D,disk_init_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////////////////////////////////////////////

d_start_init:
        ;
        ; Select sector order based on interleave factor
        ;
        LXI         H,interleave_table
        SHLD        selected_interleave_list_ptr
        LDA         interleave_factor
        CPI         1
        JZ          d_interleave_list_ready
        LXI         D,26
d_select_interleave_loop:
        DAD         D
        DCR         A
        JNZ         d_select_interleave_loop
        SHLD        selected_interleave_list_ptr
d_interleave_list_ready:


;//////////////////////////////////////

        ;
        ; Initialize the next head on a set track of the disk
        ;
d_init_next_head:
        ;
        ; Reset sector-order iterator
        ;
        LHLD        selected_interleave_list_ptr
        SHLD        interleave_list_ptr
        ;
        ; Make sure to set up first head of track zero as single-density FM
        ;
        LDA         track_nr
        ANA         A
        JZ          d_init_first_track_first_head
        ;
        ; Start with double-density MFM on track zero, second head
        ;
        CPI         0 + DISK_HEAD_1
        JZ          d_init_first_track_second_head
        ;
        ; Continue unless the whole disk has been initialized by now
        ;
        ANI         NOT-DISK_HEAD_1
        CPI         77
        JC          d_update_mfm_track_and_head_nr
        ;
        ; Initialization done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_INIT
        STA         remaining_option_flags
        LXI         D,disk_init_done_str
        JZ          d_operation_done
        LXI         D,disk_init_part_done_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Check for any remaining operations
        ;
        JMP         d_do_next_operation


;//////////////////////////////////////

        ;
        ; Setup and write single-density track with 26 sectors
        ;
d_init_first_track_first_head:
        ;
        ; Unpack one index-mark block
        ;
        LXI         D,data_buffer
        LXI         H,d_fm_index_field
        CALL        unpack_pattern_to_buffer
        ;
        ; Unpack 26 sector blocks
        ;
        MVI         B,26
d_prepare_fm_sectors_loop:
        LXI         H,d_fm_id_field
        CALL        unpack_pattern_to_buffer
        LXI         H,d_fm_data_field
        CALL        unpack_pattern_to_buffer
        DCR         B
        JNZ         d_prepare_fm_sectors_loop
        ;
        ; Unpack track lead-out block
        ;
        LXI         H,d_fm_track_tail
        CALL        unpack_pattern_to_buffer
        ;
        ; Set the sector-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 82
        LXI         D,186
        MVI         B,26
d_set_fm_sector_nr_loop:
        CALL        get_next_sector_nr
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         d_set_fm_sector_nr_loop
        ;
        ; Set the track-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 80
        MVI         B,26
        LDA         track_nr
d_set_fm_track_nr_loop:
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         d_set_fm_track_nr_loop
        ;
        ; Continue to write track to disk
        ;
        JMP         d_write_track


;//////////////////////////////////////

        ;
        ; Setup and write double-density track with 26 sectors
        ;
d_init_first_track_second_head:
        ;
        ; Unpack one index-mark block
        ;
        LXI         D,data_buffer
        LXI         H,d_mfm_index_field
        CALL        unpack_pattern_to_buffer
        ;
        ; Unpack 26 sector blocks
        ;
        MVI         B,26
d_prepare_mfm_sectors_loop:
        LXI         H,d_mfm_id_field
        CALL        unpack_pattern_to_buffer
        LXI         H,d_mfm_data_field
        CALL        unpack_pattern_to_buffer
        DCR         B
        JNZ         d_prepare_mfm_sectors_loop
        ;
        ; Unpack track lead-out block
        ;
        LXI         H,d_mfm_track_tail
        CALL        unpack_pattern_to_buffer
        ;
        ; Set the sector-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 164
        LXI         D,370
        MVI         B,26
d_set_mfm_sector_nr_loop:
        CALL        get_next_sector_nr
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         d_set_mfm_sector_nr_loop
d_update_mfm_track_and_head_nr:
        ;
        ; Set the track/head-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 162
        LXI         D,370
        MVI         B,26
        MVI         C,0
        LDA         track_nr
        ANA         A
        JP          d_head_nr_ready
        INR         C
d_head_nr_ready:
        ANI         NOT-DISK_HEAD_1
d_set_mfm_track_and_head_nr_loop:
        MOV         M,A
        INX         H
        MOV         M,C
        DCX         H
        DAD         D
        DCR         B
        JNZ         d_set_mfm_track_and_head_nr_loop


;//////////////////////////////////////

        ;
        ; Write the whole track to disk at once
        ;
d_write_track:
        ;
        ; Setup the number of retries
        ;
        MVI         A,5
        STA         retry_counter
d_attempt_track_write:
        ;
        ; Call XMON low-level format track routine
        ;
        LDA         track_nr
        MOV         B,A
        LDA         sector_nr
        MOV         C,A
        LDA         drive_number
        LXI         H,data_buffer
        CALL        DDSWTW
        JNC         d_verify_track
        ;
        ; In case of error, allow for a retry if it's one of the soft errors
        ;
        CALL        d_check_error
        RC
        JNZ         d_attempt_track_write
        JMP         d_disk_rejected


;//////////////////////////////////////

        ;
        ; Write successfull, verify track
        ;
d_verify_track:
        ;
        ; Reset interleave iterator
        ;
        LHLD        selected_interleave_list_ptr
        SHLD        interleave_list_ptr
        ;
        ; Verify readback of each sector in newly written track
        ;
        LDA         track_nr
        MOV         B,A
        MVI         A,26
        STA         remaining_sectors
d_verify_next_sector:
        LXI         H,data_buffer + 146 + 26*(327+43) + 598
        CALL        get_next_sector_nr
        MOV         C,A
        LDA         drive_number
        CALL        DDSRDW
        JNC         d_sector_ok
        CPI         ERROR_20
        JNZ         d_sector_bad
d_sector_ok:
        LDA         remaining_sectors
        DCR         A
        STA         remaining_sectors
        JNZ         d_verify_next_sector
        ;
        ; If on head 1, advance to head 0 of next track. Otherwise go to head 1
        ;
        LDA         track_nr
        ANA         A
        JM          d_continue_on_next_track
        ORI         DISK_HEAD_1
        JMP         d_continue_on_next_head

d_continue_on_next_track:
        ANI         NOT-DISK_HEAD_1
        INR         A
d_continue_on_next_head:
        STA         track_nr
        JMP         d_init_next_head


;//////////////////////////////////////

        ;
        ; Bad sector found, retry write
        ;
d_sector_bad:
        LDA         retry_counter
        ANA         A
        JZ          d_disk_rejected
        DCR         A
        STA         retry_counter
        JMP         d_attempt_track_write


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Check if an error-number is present in a list of soft-errors
        ;
d_check_error:
        PUSH        H
        PUSH        D
        ;
        ; Zero-value input is rejected immediately (NULL used for end-of-list)
        ;
        MOV         E,A
        ANA         A
        JZ          d_hard_error_detected
        ;
        ; Look up error-number in list
        ;
        LXI         H,d_soft_errors
d_look_up_soft_error_loop:
        MOV         A,E
        CMP         M
        JZ          d_soft_error_detected
        INX         H
        XRA         A
        ORA         M
        JNZ         d_look_up_soft_error_loop
        ;
        ; Error-number was not found in list, so raise as hard-error
        ;
d_hard_error_detected:
        MOV         A,E
        STC
        JMP         quit_program_with_status

        ;
        ; Soft-error number was found in list, count as retry
        ;
d_soft_error_detected:
        LDA         retry_counter
        ANA         A
        JZ          d_error_check_done
        DCR         A
        STA         retry_counter
        INR         A
d_error_check_done:
        POP         D
        POP         H
        RET


;//////////////////////////////////////

d_soft_errors:
        DB          ERROR_01
        DB          ERROR_02
        DB          ERROR_03
        DB          ERROR_04
        DB          ERROR_05
        DB          ERROR_06
        DB          NULL


;//////////////////////////////////////////////////////////////////////////////

d_fm_data_field:                    ;  163 BYTES TOTAL (164 bytes on disk)
        DB          5
        DB            6,000H        ;    0 Preamble
        DB            1,0FBH        ;    6 Data-mark
        DB          128,000H        ;    7 Data
        DB            1,0F7H        ;  135 CRC (appears as 2 bytes on disk)
        DB           27,0FFH        ;  136 Gap3

d_mfm_data_field:                   ;  327 BYTES TOTAL (328 bytes on disk)
        DB          7
        DB           12,000H        ;    0 Preamble
        DB            3,0F5H        ;   12 Marker
        DB            1,0FBH        ;   15 Data-mark
        DB          128,000H        ;   16 Data
        DB          128,000H
        DB            1,0F7H        ;  272 CRC (appears as 2 bytes on disk)
        DB           54,04EH        ;  273 Gap3

d_fm_id_field:                      ;   23 BYTES TOTAL (24 bytes on disk)
        DB          8
        DB           6,000H         ;    0 Preamble
        DB           1,0FEH         ;    6 ID-mark
        DB           1,000H         ;    7 Track number
        DB           1,000H         ;    8 Head number
        DB           1,000H         ;    9 Sector number
        DB           1,000H         ;   10 Sector length
        DB           1,0F7H         ;   11 CRC (appears as 2 bytes on disk)
        DB          11,0FFH         ;   12 Gap2

d_mfm_id_field:                     ;   43 BYTES TOTAL (44 bytes on disk)
        DB          9
        DB          12,000H         ;    0 Preamble
        DB           3,0F5H         ;   12 Marker
        DB           1,0FEH         ;   15 ID-mark
        DB           1,000H         ;   16 Track number
        DB           1,000H         ;   17 Head number
        DB           1,000H         ;   18 Sector number
        DB           1,001H         ;   19 Sector length
        DB           1,0F7H         ;   20 CRC (appears as 2 bytes on disk)
        DB          22,04EH         ;   21 Gap2

d_fm_track_tail:                    ;  537 BYTES TOTAL
        DB          3
        DB          247,0FFH        ;    0 Gap4
        DB          100,0FFH
        DB          190,0FFH

d_mfm_track_tail:                   ; 1117 BYTES TOTAL
        DB          6
        DB          255,04EH        ;    0 Gap4
        DB          255,04EH
        DB           27,04EH
        DB          255,04EH
        DB          255,04EH
        DB           70,04EH

d_fm_index_field:                   ;   73 BYTES TOTAL
        DB          4
        DB          40,0FFH         ;    0 Gap
        DB           6,000H         ;   40 Preamble
        DB           1,0FCH         ;   46 Index-mark
        DB          26,0FFH         ;   47 Gap1

d_mfm_index_field:                  ;  146 BYTES TOTAL
        DB          5
        DB          80,04EH         ;    0 Gap
        DB          12,000H         ;   80 Preamble
        DB           3,0F6H         ;   92 Marker
        DB           1,0FCH         ;   95 Index-mark
        DB          50,04EH         ;   96 Gap1


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Double-sided TOS disk: Format
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Format (high-level format) of double-sided disk
        ;
d_format_disk:
        ;
        ; Start right away if this step follows another operation
        ;
        LDA         option_flags
        ANA         A
        JM          d_start_format
        ORI         OPT_STARTED
        STA         option_flags
        ;
        ; Also start right away if drive formatted is not drive 0
        ;
        LDA         drive_number
        ANA         A
        JNZ         d_start_format
        ;
        ; Otherwise prompt user to start
        ;
        LXI         D,disk_format_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////////////////////////////////////////////

d_start_format:
        ;
        ; Check if there's already a TOS-II double-sided filesystem on the disk
        ;
        LXI         B,1*DISK_TRACK + 26*DISK_SECTOR
        LXI         H,data_buffer
        LDA         drive_number
        CALL        DDSRDW
        RC
        LXI         H,data_buffer + 011H
        LXI         D,tos_dsdd_signature
        MVI         C,8
d_verify_format_signature_loop:
        LDAX        D
        CMP         M
        JNZ         d_write_new_filesys
        INX         H
        INX         D
        DCR         C
        JNZ         d_verify_format_signature_loop
        ;
        ; If filesystem already exists, prompt user if they want to overwrite
        ;
        LXI         D,rewrite_filesys_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        ;
        ; Wait for user response to prompt
        ;
        CALL        get_prompt_input
        ;
        ; Expect a single 'Y' to continue
        ;
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////////////////////////////////////////////

d_write_new_filesys:
        ;
        ; Write new mapfile data to disk
        ;
        LXI         H,data_buffer
        LXI         B,256
        XRA         A
        CALL        FILLSTR
        LXI         H,data_buffer
        MVI         M,0FFH
        INX         H
        MVI         M,0FFH
        INX         H
        MVI         M,0FFH
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 1*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        LXI         H,data_buffer
        LXI         B,256
        XRA         A
        CALL        FILLSTR
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 2*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        ;
        ; Write new error file link block to disk
        ;
        LXI         D,data_buffer
        LXI         H,dsdd_err_file_linking_data
        LXI         B,24*2
        CALL        COPYSTR
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 3*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        ;
        ; Write new directory file link block to disk
        ;
        LXI         H,data_buffer
        LXI         B,256
        XRA         A
        CALL        FILLSTR
        LXI         D,data_buffer
        LXI         H,dsdd_dir_file_linking_data
        LXI         B,20*2
        CALL        COPYSTR
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 4*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        LXI         H,data_buffer
        LXI         B,256
        XRA         A
        CALL        FILLSTR
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 5*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        ;
        ; Write new directory file data to disk
        ;
        LXI         H,data_buffer
        LXI         D,020H
        MVI         B,8
d_setup_dir_block_loop:
        MVI         M,07FH
        DAD         D
        DCR         B
        JNZ         d_setup_dir_block_loop
        LXI         B,1*DISK_TRACK + 6*DISK_SECTOR
d_write_next_dir_block:
        LXI         H,data_buffer
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        INR         C
        MOV         A,C
        CPI         26
        JC          d_write_next_dir_block
        ;
        ; Write new label file data to disk
        ;
        LXI         H,data_buffer
        LXI         B,256
        XRA         A
        CALL        FILLSTR
        LXI         H,tos_name_str
        LXI         D,data_buffer
        LXI         B,13
        CALL        COPYSTR
        LXI         D,data_buffer + 011H
        LXI         H,tos_dsdd_signature
        LXI         B,8
        CALL        COPYSTR
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 26*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        ;
        ; Write new errorfile data to disk
        ;
        LXI         H,d_errorfile_data
        LXI         B,(1 + DISK_HEAD_1)*DISK_TRACK + 1*DISK_SECTOR
        LXI         D,256
d_write_next_err_block:
        LDA         drive_number
        CALL        DDSWRW
        JC          d_operation_aborted
        DAD         D
        INR         C
        MOV         A,C
        CPI         25
        JC          d_write_next_err_block
        ;
        ; Format done, clear from remaining options
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_FORMAT
        STA         remaining_option_flags
        ;
        ; Transfer system if system flag set
        ;
        LDA         option_flags
        ANI         OPT_SYSTEM
        JNZ         d_do_next_operation
        LXI         D,non_sys_disk_str
        JMP         d_operation_done


;//////////////////////////////////////////////////////////////////////////////

dsdd_err_file_linking_data:
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 1*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 2*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 3*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 4*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 5*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 6*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 7*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 8*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 9*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 10*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 11*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 12*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 13*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 14*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 15*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 16*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 17*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 18*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 19*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 20*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 21*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 22*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 23*DISK_SECTOR
        DW          (1 + DISK_HEAD_1)*DISK_TRACK + 24*DISK_SECTOR

dsdd_dir_file_linking_data:
        DW          1*DISK_TRACK + 6*DISK_SECTOR
        DW          1*DISK_TRACK + 7*DISK_SECTOR
        DW          1*DISK_TRACK + 8*DISK_SECTOR
        DW          1*DISK_TRACK + 9*DISK_SECTOR
        DW          1*DISK_TRACK + 10*DISK_SECTOR
        DW          1*DISK_TRACK + 11*DISK_SECTOR
        DW          1*DISK_TRACK + 12*DISK_SECTOR
        DW          1*DISK_TRACK + 13*DISK_SECTOR
        DW          1*DISK_TRACK + 14*DISK_SECTOR
        DW          1*DISK_TRACK + 15*DISK_SECTOR
        DW          1*DISK_TRACK + 16*DISK_SECTOR
        DW          1*DISK_TRACK + 17*DISK_SECTOR
        DW          1*DISK_TRACK + 18*DISK_SECTOR
        DW          1*DISK_TRACK + 19*DISK_SECTOR
        DW          1*DISK_TRACK + 20*DISK_SECTOR
        DW          1*DISK_TRACK + 21*DISK_SECTOR
        DW          1*DISK_TRACK + 22*DISK_SECTOR
        DW          1*DISK_TRACK + 23*DISK_SECTOR
        DW          1*DISK_TRACK + 24*DISK_SECTOR
        DW          1*DISK_TRACK + 25*DISK_SECTOR

d_errorfile_data:
        DB          085H,'END OF FILE                                                    '
        DB          085H,'SECTOR MISSING                                                 '
        DB          085H,'CRC ERROR                                                      '
        DB          085H,'TIMING ERROR READ/WRITE XFER                                   '
        DB          085H,'NO ADDRESS MARK                                                '
        DB          085H,'DISKETTE OPERATION TIMEOUT                                     '
        DB          085H,'TIMING ERROR IN READ OPERATION                                 '
        DB          085H,'BUSY-BIT TIMEOUT                                               '
        DB          085H,'DRIVE NOT READY                                                '
        DB          085H,'NAME NOT IN DIR AND DIR FULL                                   '
        DB          085H,'NAME NOT IN DIRECTORY                                          '
        DB          085H,'PROGRAM NAME NOT FOUND                                         '
        DB          085H,'ILLEGAL DIRECTORY ENTRY                                        '
        DB          085H,'DIRECTORY BLOCK ERROR - LOAD                                   '
        DB          085H,'DATA LENGTH ERROR DURING LOAD                                  '
        DB          085H,'DISKETTE MAP MISSING                                           '
        DB          085H,'NON-VALID DISKETTE COMMAND                                     '
        DB          085H,'IMPROPER UNIT SPECIFICATION                                    '
        DB          085H,'CONVERSION TABLE MISSING                                       '
        DB          085H,'DRIVE NUMBER NOT 0-3                                           '
        DB          085H,'FILE PROTECTED                                                 '
        DB          085H,'DE-EDIT NONHEX DIGIT (0-9,A-F)                                 '
        DB          085H,'INPUT FROM NON-INPUT FILE                                      '
        DB          085H,'READ AFTER END-OF-FILE                                         '
        DB          085H,'OUTPUT TO NON-OUTPUT FILE                                      '
        DB          085H,'UNASSIGNED DEVICE                                              '
        DB          085H,'UNKNOWN DEVICE TYPE                                            '
        DB          085H,'COM/FNAM NOT LETTER/DIGIT 1ST                                  '
        DB          085H,'COMMAND OR FILE NAME LENGTH OUT OF RANGE                       '
        DB          085H,'COMMAND UNIT NOT :FN: OR :DN:                                  '
        DB          085H,'TOS NOT LOADED                                                 '
        DB          085H,'COMMAND NOT TERMINATED PROPERLY                                '
        DB          085H,'DELETED DATA RECORD                                            '
        DB          085H,'LOGICAL UNIT NAME UNKNOWN                                      '
        DB          085H,'WRITE ON NON-BLOCK FILE                                        '
        DB          085H,'WRITE/READ MISSING IN CTL-BLK                                  '
        DB          085H,'READ ON FILETYPE OTHER THAN 4,5                                '
        DB          085H,'LINE OVERFLOW                                                  '
        DB          085H,'IMPROPER PARAMETER OR PARAMETER STRING                         '
        DB          085H,'FILE ALREADY OPEN                                              '
        DB          085H,'NO OPEN-ROUTINE IN CTL-BLK                                     '
        DB          085H,'CLOSE ON CLOSED FILE                                           '
        DB          085H,'NO CLOSE-ROUTINE IN CTL-BLK                                    '
        DB          085H,'BUFFER CHAIN DESTROYED                                         '
        DB          085H,'BUFFER HEADER IMPROPER                                         '
        DB          085H,'IMPROPER FILE DESIGNATOR                                       '
        DB          085H,'IMPROPER ASSIGNMENT FORMAT                                     '
        DB          085H,'NO ROOM ON DISKETTE                                            '
        DB          085H,'ILLEGAL BUFFER TYPE                                            '
        DB          085H,'NON-EXISTENT FILE NAME - INPUT                                 '
        DB          085H,'OUTPUT FILE ALREADY ON DISKETTE                                '
        DB          085H,'NO ROOM ON DISKETTE                                            '
        DB          085H,'IBM FILENAME > 8 CHARACTERS                                    '
        DB          085H,'TRACK NUMBER > 76                                              '
        DB          085H,'SECTOR NUMBER = 0 OR > 26                                      '
        DB          085H,'BUFFER ADDRESS ZERO                                            '
        DB          085H,'ROUTINE NOT AVAILABLE                                          '
        DB          085H,'UNKNOWN DISKETTE CONTROLLER                                    '
        DB          085H,'NON RELOCATABLE FORMAT                                         '
        DB          085H,'UNDEFINED EXTERNALS                                            '
        DB          085H,'PROM CHECKSUM ERROR                                            '
        DB          085H,'IMPROPER XRAM ADDRESS                                          '
        DB          085H,'XRAM CRC ERROR                                                 '
        DB          085H,'NO XRAM CONNECTED                                              '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE                                    '
        DB          085H,'ATTEMPT TO RE-OPEN NON INPUT FILE                              '
        DB          085H,'FILE NOT DELETED                                               '
        DB          085H,'ATTEMPT TO SCAN ON OTHER FCB TYPES THAN 4 OR 5                 '
        DB          085H,'NEW NAME ALREADY EXISTS                                        '
        DB          085H,'PHYSICAL FUNCTION TABLE ENTRY INDEX OUT OF RANGE               '
        DB          085H,'IMPROPER SECTOR LENGTH                                         '
        DB          085H,'IMPROPER VOLUME FORMAT                                         '
        DB          085H,'END-OF-BLOCK                                                   '
        DB          085H,'INVALID RANDOM ACCESS                                          '
        DB          085H,'OUTPUT FILE NOT ON DISKETTE                                    '


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Double-sided TOS disk: System transfer
;//
;//////////////////////////////////////////////////////////////////////////////

d_transfer_system:
        ;
        ; Print copying system status message
        ;
        LXI         D,copying_system_str
        LHLD        CO_FCB
        CALL        PUT
        RC


;//////////////////////////////////////

        ;
        ; Prepare to copy system files to formated disk
        ;
        XRA         A
        STA         directory_iterator
        LDA         sys_drive_number
        STA         directory_iterator + 001H
        ;
        ; Scan through directory for files with the system attribute set
        ;
d_check_next_file:
        ;
        ; Look up next file in directory
        ;
        MVI         B,'D'
        LXI         H,directory_iterator
        CALL        NEXTFILE
        JC          d_no_more_files
        SHLD        file_entry_ptr
        ;
        ; Check status byte of file entry
        ;
        MOV         A,M
        ANA         A
        JNZ         d_check_next_file
        CPI         07FH
        JZ          d_transfer_from_disk_complete
        ;
        ; Get file attribute of source file
        ;
        LXI         D,00EH
        DAD         D
        ;
        ; Check file attributes for sys file and not direct-access/format file
        ;
        MOV         A,M
        ANI         ATTR_S_DSDD
        JZ          d_check_next_file
        MOV         A,M
        ANI         ATTR_X_DSDD
        JNZ         d_check_next_file
        INX         H
        INX         H
        MOV         A,M
        ANI         ATTR_F_DSDD
        JNZ         d_check_next_file
        ;
        ; Read filename from file entry
        ;
        LHLD        file_entry_ptr
        INX         H
        PUSH        H
        LXI         D,file_name
        LXI         B,6
        CALL        COPYSTR
        POP         H
        LXI         D,008H
        DAD         D
        LXI         D,file_name + 6
        LXI         B,3
        CALL        COPYSTR
        ;
        ; Print filename from field in file entry
        ;
        LDA         sys_drive_number
        MVI         B,'D'
        LHLD        file_entry_ptr
        INX         H
        CALL        PUTFNAME
        RC
        ;
        ; Copy file
        ;
        CALL        copy_file
        JC          d_operation_aborted
        LXI         D,copied_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        JMP         d_check_next_file


;//////////////////////////////////////

d_no_more_files:
        ANA         A
        STC
        JNZ         d_operation_aborted
d_transfer_from_disk_complete:
        ;
        ; Transfer system done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_SYSTEM
        STA         remaining_option_flags
        LXI         D,format_sys_disk_ok_str
        JMP         d_operation_done


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Double-sided TOS disk: Update label
;//
;//////////////////////////////////////////////////////////////////////////////

d_update_label:
        ;
        ; Overwrite old label with new label
        ;
        LXI         D,data_buffer
        LXI         H,tos_name_str
        LXI         B,13
        CALL        COPYSTR
        ;
        ; Write changes back to disk
        ;
        LXI         H,data_buffer
        LXI         B,1*DISK_TRACK + 26*DISK_SECTOR
        LDA         drive_number
        CALL        DDSWRW
        RC
        ;
        ; Update label done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_LABEL
        STA         remaining_option_flags
        LXI         D,label_changed_str
        JMP         d_operation_done


;//////////////////////////////////////////////////////////////////////////////

tos_name_str:
        DS          13

tos_dsdd_signature:
        DB          'TANDBERG'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Single-sided TOS disk entry
;//
;//////////////////////////////////////////////////////////////////////////////

sssd_disk_entry:
        ;
        ; Set default options
        ;
        MVI         A,001H
        STA         interleave_factor
        STA         interleave_factor_bcd
        MVI         C,OPT_FORMAT
        ;
        ; Check if format- or disk-init related arguments have been provided
        ;
        LHLD        args_str_char_ptr
        MOV         A,M
        CPI         CR
        JZ          f_start_operations
        CPI         ','
        JZ          f_parse_disk_init_options


;//////////////////////////////////////

        ;
        ; Options related to disk formatting
        ; Retrieve label-name from argument string
        ;
        MOV         A,M
        CALL        LDIG
        JC          invalid_drive
        LXI         D,intel_name_str
        MVI         B,6
f_get_label_name_loop:
        STAX        D
        INX         H
        INX         D
        DCR         B
        JZ          f_label_name_ready
        MOV         A,M
        CALL        LDIG
        JNC         f_get_label_name_loop
f_label_name_ready:
        MOV         A,M
        CPI         '.'
        JNZ         f_label_ready
        INX         H
        MOV         A,M
        CALL        LDIG
        JC          invalid_drive
        LXI         D,intel_name_str+6
        MVI         B,3
f_get_label_ext_loop:
        STAX        D
        INX         H
        INX         D
        DCR         B
        JZ          f_label_ready
        MOV         A,M
        CALL        LDIG
        JNC         f_get_label_ext_loop
f_label_ready:
        ;
        ; Expect an additional command line option switch after label name
        ;
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          f_options_ready
        CPI         ','
        JNZ         invalid_drive
        ;
        ; Check the particular command line switch, don't format if L only
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CALL        UPCHAR
        CPI         'L'
        JZ          f_add_update_label_option
        PUSH        PSW
        MOV         A,C
        ORI         OPT_FORMAT
        MOV         C,A
        POP         PSW
        CPI         'S'
        JZ          f_add_transfer_system_option
        JMP         f_verify_disk_init_option

f_add_update_label_option:
        ;
        ; Add update label flag
        ;
        MOV         A,C
        ORI         OPT_LABEL
        MOV         C,A
        ;
        ; Expect no more arguments after this
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JNZ         invalid_drive
        JMP         f_options_ready

f_add_transfer_system_option:
        ;
        ; Add transfer system flag
        ;
        MOV         A,C
        ORI         OPT_SYSTEM
        MOV         C,A
        ;
        ; Check for more arguments
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          f_options_ready
        CPI         ','
        JNZ         invalid_drive

;//////////////////////////////////////

        ;
        ; Options related to disk initialization
        ;
f_parse_disk_init_options:
        ;
        ; Get first character of disk-initialize arguments
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CALL        UPCHAR
f_verify_disk_init_option:
        ;
        ; Expect disk initialization to be explicitly specified
        ;
        CPI         'I'
        JNZ         invalid_drive
        ;
        ; Add inititalize disk flag
        ;
        MOV         A,C
        ORI         OPT_INIT
        MOV         C,A
        ;
        ; Check for interleave option
        ;
        INX         H
        CALL        get_next_args_char
        MOV         A,M
        CPI         CR
        JZ          f_options_ready
        CPI         ','
        JNZ         invalid_drive
        ;
        ; Get sector interleave argument as a BCD number
        ;
        MVI         B,000H
        INX         H
        CALL        get_next_args_char
f_parse_next_interleave_digit:
        SUI         '0'
        JC          invalid_drive
        CPI         10
        JNC         invalid_drive
        PUSH        PSW
        MOV         A,B
        RLC
        RLC
        RLC
        RLC
        ANI         0F0H
        MOV         B,A
        POP         PSW
        ORA         B
        MOV         B,A
        INX         H
        MOV         A,M
        CPI         CR
        JNZ         f_parse_next_interleave_digit
        MOV         A,B
        STA         interleave_factor_bcd
        ;
        ; Convert sector interleave from BCD number to binary value
        ;
        MVI         E,0
f_convert_interleave_factor_loop:
        MOV         A,B
        SUI         010H
        JC          f_interleave_factor_ready
        MOV         B,A
        MOV         A,E
        ADI         10
        MOV         E,A
        JMP         f_convert_interleave_factor_loop

f_interleave_factor_ready:
        MOV         A,E
        ADD         B
        STA         interleave_factor


;//////////////////////////////////////

        ;
        ; Store final option flags and begin operation
        ;
f_options_ready:
        MOV         A,C
        STA         option_flags


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Run through all tasks set by command-line options
        ;
f_start_operations:
        LDA         option_flags
        STA         remaining_option_flags
        ;
        ; Run the next pending task
        ;
f_do_next_operation:
        LDA         remaining_option_flags
        MOV         C,A
        ANI         OPT_LABEL
        JNZ         f_update_label
        MOV         A,C
        ANI         OPT_INIT
        JNZ         f_initialize_disk
        MOV         A,C
        ANI         OPT_FORMAT
        JNZ         f_format_disk
        MOV         A,C
        ANI         OPT_SYSTEM
        JNZ         f_transfer_system
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////

f_operation_aborted:
        LXI         D,operation_aborted_str
        JMP         f_operation_done


;//////////////////////////////////////

f_disk_rejected:
        LXI         D,disk_rejected_str


;//////////////////////////////////////

f_operation_done:
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JZ          f_start_operations
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Single-sided TOS disk: Initialize 
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Initialization (low-level format) of single-sided disk
        ;
f_initialize_disk:
        ;
        ; Reset disk drive to track zero
        ;
        LDA         drive_number
        CALL        DCALW
        RC
        XRA         A
        STA         track_nr
        ;
        ; Check for interleave factor within range
        ;
        LDA         interleave_factor
        CPI         26
        JNC         invalid_drive
        ;
        ; Start right away if this step follows another operation
        ;
        LDA         option_flags
        ANA         A
        JM          f_start_init
        ORI         OPT_STARTED
        STA         option_flags
        ;
        ; Also start right away if drive formatted is not drive 0
        ;
        LDA         drive_number
        ANA         A
        JNZ         f_start_init
        ;
        ; Otherwise prompt user to start
        ;
        LXI         D,disk_init_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////////////////////////////////////////////

f_start_init:
        ;
        ; Select sector order based on interleave factor
        ;
        LXI         H,interleave_table
        SHLD        selected_interleave_list_ptr
        LDA         interleave_factor
        CPI         1
        JZ          f_interleave_list_ready
        LXI         D,26
f_select_interleave_loop:
        DAD         D
        DCR         A
        JNZ         f_select_interleave_loop
        SHLD        selected_interleave_list_ptr
f_interleave_list_ready:


;//////////////////////////////////////

        ;
        ; Initialize a set track of the disk
        ;
f_init_next_track:
        ;
        ; Reset sector-order iterator
        ;
        LHLD        selected_interleave_list_ptr
        SHLD        interleave_list_ptr
        ;
        ; Make sure to set up track zero as single-density FM
        ;
        LDA         track_nr
        ANA         A
        JZ          f_init_first_track
        ;
        ; Continue unless the whole disk has been initialized by now
        ;
        CPI         77
        JC          f_update_track_nr
        ;
        ; Initialization done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_INIT
        STA         remaining_option_flags
        LXI         D,disk_init_done_str
        JZ          f_operation_done
        LXI         D,disk_init_part_done_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        ;
        ; Check for any remaining operations
        ;
        JMP         f_do_next_operation


;//////////////////////////////////////

        ;
        ; Setup and write single-density track with 26 sectors
        ;
f_init_first_track:
        ;
        ; Unpack one index-mark block
        ;
        LXI         D,data_buffer
        LXI         H,f_index_field
        CALL        unpack_pattern_to_buffer
        ;
        ; Unpack 26 sector blocks
        ;
        MVI         B,26
f_prepare_sectors_loop:
        LXI         H,f_id_field
        CALL        unpack_pattern_to_buffer
        LXI         H,f_data_field
        CALL        unpack_pattern_to_buffer
        DCR         B
        JNZ         f_prepare_sectors_loop
        ;
        ; Unpack track lead-out block
        ;
        LXI         H,f_track_tail
        CALL        unpack_pattern_to_buffer
        ;
        ; Set the sector-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 82
        LXI         D,186
        MVI         B,26
f_set_sector_nr_loop:
        CALL        get_next_sector_nr
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         f_set_sector_nr_loop
        ;
        ; Set the track-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 80
        MVI         B,26
        LDA         track_nr
f_set_track_nr_loop:
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         f_set_track_nr_loop
        ;
        ; Continue to write track to disk
        ;
        JMP         f_write_track


;//////////////////////////////////////

        ;
        ; Update and write single-density track with 26 sectors
        ;
f_update_track_nr:
        ;
        ; Set the track-number in the address-marks of the track data
        ;
        LXI         H,data_buffer + 80
        LXI         D,186
        MVI         B,26
        LDA         track_nr
f_update_track_nr_loop:
        MOV         M,A
        DAD         D
        DCR         B
        JNZ         f_update_track_nr_loop


;//////////////////////////////////////

        ;
        ; Write the whole track to disk at once
        ;
f_write_track:
        ;
        ; Setup the number of retries
        ;
        MVI         A,5
        STA         retry_counter
f_attempt_track_write:
        ;
        ; Call XMON low-level format track routine
        ;
        LDA         track_nr
        MOV         B,A
        LDA         sector_nr
        MOV         C,A
        LDA         drive_number
        LXI         H,data_buffer
        CALL        DSWTW
        JNC         f_verify_track
        ;
        ; In case of error, allow for a retry if it's one of the soft errors
        ;
        CALL        f_check_error
        RC
        JNZ         f_attempt_track_write
        JMP         f_disk_rejected


;//////////////////////////////////////

        ;
        ; Write successfull, verify track
        ;
f_verify_track:
        ;
        ; Reset interleave iterator
        ;
        LHLD        selected_interleave_list_ptr
        SHLD        interleave_list_ptr
        ;
        ; Verify readback of each sector in newly written track
        ;
        LDA         track_nr
        MOV         B,A
        MVI         A,26
        STA         remaining_sectors
f_verify_next_sector:
        LXI         H,data_buffer + 73 + 26*(163+23) + 1091
        CALL        get_next_sector_nr
        MOV         C,A
        LDA         drive_number
        CALL        DSRDW
        JC          f_sector_bad
        LDA         remaining_sectors
        DCR         A
        STA         remaining_sectors
        JNZ         f_verify_next_sector
        ;
        ; Advance to next track
        ;
        LDA         track_nr
        INR         A
        STA         track_nr
        JMP         f_init_next_track


;//////////////////////////////////////

        ;
        ; Bad sector found, retry write
        ;
f_sector_bad:
        LDA         retry_counter
        ANA         A
        JZ          f_disk_rejected
        DCR         A
        STA         retry_counter
        JMP         f_attempt_track_write


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Check if an error-number is present in a list of soft-errors
        ;
f_check_error:
        PUSH        H
        PUSH        D
        ;
        ; Zero-value input is rejected immediately (NULL used for end-of-list)
        ;
        MOV         E,A
        ANA         A
        JZ          f_hard_error_detected
        ;
        ; Look up error-number in list
        ;
        LXI         H,f_soft_errors
f_look_up_soft_error_loop:
        MOV         A,E
        CMP         M
        JZ          f_soft_error_detected
        INX         H
        XRA         A
        ORA         M
        JNZ         f_look_up_soft_error_loop
        ;
        ; Error-number was not found in list, so raise as hard-error
        ;
f_hard_error_detected:
        MOV         A,E
        STC
        JMP         quit_program_with_status

        ;
        ; Soft-error number was found in list, count as retry
        ;
f_soft_error_detected:
        LDA         retry_counter
        ANA         A
        JZ          f_error_check_done
        DCR         A
        STA         retry_counter
        INR         A
f_error_check_done:
        POP         D
        POP         H
        RET


;//////////////////////////////////////

f_soft_errors:
        DB          ERROR_01
        DB          ERROR_02
        DB          ERROR_03
        DB          ERROR_04
        DB          ERROR_05
        DB          ERROR_06
        DB          NULL


;//////////////////////////////////////////////////////////////////////////////

f_data_field:                       ;  163 BYTES TOTAL (164 bytes on disk)
        DB          5
        DB            6,000H        ;    0 Preamble
        DB            1,0FBH        ;    6 Data-mark
        DB          128,000H        ;    7 Data
        DB            1,0F7H        ;  135 CRC (appears as 2 bytes on disk)
        DB           27,0FFH        ;  136 Gap3

f_id_field:                         ;   23 BYTES TOTAL (24 bytes on disk)
        DB          8
        DB           6,000H         ;    0 Preamble
        DB           1,0FEH         ;    6 ID-mark
        DB           1,000H         ;    7 Track number
        DB           1,000H         ;    8 Head number
        DB           1,000H         ;    9 Sector number
        DB           1,000H         ;   10 Sector length
        DB           1,0F7H         ;   11 CRC (appears as 2 bytes on disk)
        DB          11,0FFH         ;   12 Gap2

f_track_tail:                       ;  537 BYTES TOTAL
        DB          3
        DB          247,0FFH        ;    0 Gap4
        DB          100,0FFH
        DB          190,0FFH

f_index_field:                      ;   73 BYTES TOTAL
        DB          4
        DB          40,0FFH         ;    0 Gap
        DB           6,000H         ;   40 Preamble
        DB           1,0FCH         ;   46 Index-mark
        DB          26,0FFH         ;   47 Gap1


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Single-sided TOS disk: Format
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Format (high-level format) of single-sided disk
        ;
f_format_disk:
        ;
        ; Start right away if this step follows another operation
        ;
        LDA         option_flags
        ANA         A
        JM          f_start_format
        ORI         OPT_STARTED
        STA         option_flags
        ;
        ; Also start right away if drive formatted is not drive 0
        ;
        LDA         drive_number
        ANA         A
        JNZ         f_start_format
        ;
        ; Otherwise prompt user to start
        ;
        LXI         D,disk_format_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        CALL        get_prompt_input
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////

f_start_format:
        ;
        ; Check if there is already an Intel filesystem on the disk
        ;
        LXI         H,dir_filename
        LDA         drive_number
        CALL        LOCDIR
        JC          f_write_new_filesys
        ;
        ; If filesystem already exists, prompt user if they want to overwrite
        ;
        LXI         D,rewrite_filesys_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        RC
        ;
        ; Wait for user response to prompt
        ;
        CALL        get_prompt_input
        ;
        ; Expect a single 'Y' to continue
        ;
        CPI         'Y'
        JNZ         quit_program


;//////////////////////////////////////////////////////////////////////////////

f_write_new_filesys:
        ;
        ; Write new errorfile data to disk
        ;
        LXI         H,f_errorfile_data
        LXI         B,0*DISK_TRACK + 1*DISK_SECTOR
        LXI         D,128
f_write_next_err_block:
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        DAD         D
        INR         C
        MOV         A,C
        CPI         24
        JC          f_write_next_err_block
        ;
        ; Write new errorfile link block to disk
        ;
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,data_buffer + 004H
        MVI         A,001H
f_link_next_err_block:
        MOV         M,A
        INX         H
        INX         H
        INR         A
        CPI         24
        JC          f_link_next_err_block
        LXI         H,data_buffer
        LXI         B,0*DISK_TRACK + 24*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Write new label file link block to disk
        ;
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,0*DISK_TRACK + 26*DISK_SECTOR
        SHLD        data_buffer + 004H
        LXI         B,0*DISK_TRACK + 25*DISK_SECTOR
        LXI         H,data_buffer
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Write new label file data to disk
        ;
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,intel_name_str
        LXI         D,data_buffer
        LXI         B,9
        CALL        COPYSTR
        LXI         H,data_buffer
        LXI         B,0*DISK_TRACK + 26*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Write new directory file link block to disk
        ;
        LXI         H,data_buffer + 004H
        LXI         B,1*DISK_TRACK + 2*DISK_SECTOR
f_link_next_dir_block:
        MOV         M,C
        INX         H
        MOV         M,B
        INX         H
        INR         C
        MOV         A,C
        CPI         27
        JC          f_link_next_dir_block
        LXI         B,1*DISK_TRACK + 1*DISK_SECTOR
        LXI         H,data_buffer
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Write new directory file data to disk
        ;
        LXI         B,1*DISK_TRACK + 2*DISK_SECTOR
        LXI         H,first_directory_block
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        LXI         B,1*DISK_TRACK + 3*DISK_SECTOR
        LXI         H,empty_directory_block
f_write_next_dir_block:
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        INR         C
        MOV         A,C
        CPI         27
        JC          f_write_next_dir_block
        ;
        ; Write new mapfile link block to disk
        ;
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,2*DISK_TRACK + 2*DISK_SECTOR
        SHLD        data_buffer + 004H
        LXI         H,2*DISK_TRACK + 3*DISK_SECTOR
        SHLD        data_buffer + 006H
        LXI         H,data_buffer
        LXI         B,2*DISK_TRACK + 1*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Write new mapfile data to disk
        ;
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,0FFFFH
        SHLD        data_buffer
        SHLD        data_buffer + 002H
        SHLD        data_buffer + 004H
        MVI         A,0FEH
        STA         data_buffer + 006H
        LXI         H,data_buffer
        LXI         B,2*DISK_TRACK + 2*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        LXI         H,data_buffer
        LXI         B,128
        XRA         A
        CALL        FILLSTR
        LXI         H,data_buffer
        LXI         B,2*DISK_TRACK + 3*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Format done, clear from remaining options
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_FORMAT
        STA         remaining_option_flags
        ;
        ; Transfer system if system flag set
        ;
        LDA         option_flags
        ANI         OPT_SYSTEM
        JNZ         f_do_next_operation
        LXI         D,non_sys_disk_str
        JMP         f_operation_done


;//////////////////////////////////////////////////////////////////////////////

first_directory_block:
        DB          000H
        DB          'ISIS',NULL,NULL
        DB          'DIR'
        DB          ATTR_I + ATTR_F
        DB          128
        DW          25
        DW          1*DISK_TRACK + 1*DISK_SECTOR

        DB          000H
        DB          'ISIS',NULL,NULL
        DB          'MAP'
        DB          ATTR_I + ATTR_F
        DB          128
        DW          2
        DW          2*DISK_TRACK + 1*DISK_SECTOR

        DB          000H
        DB          'ISIS',NULL,NULL
        DB          'LAB'
        DB          ATTR_I + ATTR_F
        DB          128
        DW          1
        DW          0*DISK_TRACK + 25*DISK_SECTOR

        DB          000H
        DB          'ISIS',NULL,NULL
        DB          'ERR'
        DB          ATTR_I + ATTR_F
        DB          128
        DW          23
        DW          0*DISK_TRACK + 24*DISK_SECTOR

empty_directory_block:
        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        Dw          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR

        DB          07FH
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL
        DB          ATTR_NONE
        DB          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR


;//////////////////////////////////////

f_errorfile_data:
        DB          085H,'END OF FILE                    '
        DB          085H,'SECTOR MISSING                 '
        DB          085H,'CRC ERROR                      '
        DB          085H,'TIMING ERROR READ/WRITE XFER   '
        DB          085H,'NO ADDRESS MARK                '
        DB          085H,'DISKETTE OPERATION TIMEOUT     '
        DB          085H,'TIMING ERROR IN READ OPERATION '
        DB          085H,'BUSY-BIT TIMEOUT               '
        DB          085H,'DRIVE NOT READY                '
        DB          085H,'NAME NOT IN DIR AND DIR FULL   '
        DB          085H,'NAME NOT IN DIRECTORY          '
        DB          085H,'PROGRAM NAME NOT FOUND         '
        DB          085H,'ILLEGAL DIRECTORY ENTRY        '
        DB          085H,'DIRECTORY BLOCK ERROR - LOAD   '
        DB          085H,'DATA LENGTH ERROR DURING LOAD  '
        DB          085H,'DISKETTE MAP MISSING           '
        DB          085H,'NON-VALID DISKETTE COMMAND     '
        DB          085H,'IMPROPER UNIT SPECIFICATION    '
        DB          085H,'CONVERSION TABLE MISSING       '
        DB          085H,'DRIVE NUMBER NOT 0-3           '
        DB          085H,'FILE PROTECTED                 '
        DB          085H,'DE-EDIT NONHEX DIGIT (0-9,A-F) '
        DB          085H,'INPUT FROM NON-INPUT FILE      '
        DB          085H,'READ AFTER END-OF-FILE         '
        DB          085H,'OUTPUT TO NON-OUTPUT FILE      '
        DB          085H,'UNASSIGNED DEVICE              '
        DB          085H,'UNKNOWN DEVICE TYPE            '
        DB          085H,'COM/FNAM NOT LETTER/DIGIT 1ST  '
        DB          085H,'COM/FNAM LENGTH OUT OF RANGE   '
        DB          085H,'COMMAND UNIT NOT :FN: OR :MN:  '
        DB          085H,'TOS NOT LOADED                 '
        DB          085H,'COMMAND NOT TERMINATED PROPERLY'
        DB          085H,'DELETED DATA RECORD            '
        DB          085H,'LOGICAL UNIT NAME UNKNOWN      '
        DB          085H,'WRITE ON NON-BLOCK FILE        '
        DB          085H,'WRITE/READ MISSING IN CTL-BLK  '
        DB          085H,'READ ON FILETYPE OTHER THAN 4,5'
        DB          085H,'LINE OVERFLOW                  '
        DB          085H,'IMPROPER PARAMETER             '
        DB          085H,'FILE ALREADY OPEN              '
        DB          085H,'NO OPEN-ROUTINE IN CTL-BLK     '
        DB          085H,'CLOSE ON CLOSED FILE           '
        DB          085H,'NO CLOSE-ROUTINE IN CTL-BLK    '
        DB          085H,'BUFFER CHAIN DESTROYED         '
        DB          085H,'BUFFER HEADER IMPROPER         '
        DB          085H,'IMPROPER FILE DESIGNATOR       '
        DB          085H,'IMPROPER ASSIGNMENT FORMAT     '
        DB          085H,'NO ROOM ON DISKETTE            '
        DB          085H,'ILLEGAL BUFFER TYPE            '
        DB          085H,'NON-EXISTENT FILE NAME - INPUT '
        DB          085H,'OUTPUT FILE ALREADY ON DISKETTE'
        DB          085H,'NO ROOM ON DISKETTE            '
        DB          085H,'FILENAME > 8 CHARACTERS        '
        DB          085H,'TRACK NUMBER > 76              '
        DB          085H,'SECTOR NUMBER = 0 OR > 26      '
        DB          085H,'BUFFER ADDRESS ZERO            '
        DB          085H,'ROUTINE NOT AVAILABLE          '
        DB          085H,'UNKNOWN DISKETTE CONTROLLER    '
        DB          085H,'NON RELOCATABLE FORMAT         '
        DB          085H,'UNDEFINED EXTERNALS            '
        DB          085H,'PROM CHECKSUM ERROR            '
        DB          085H,'IMPROPER XRAM ADDRESS          '
        DB          085H,'XRAM CRC ERROR                 '
        DB          085H,'NO XRAM CONNECTED              '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'UNKNOWN TOS21 ERROR MESSAGE    '
        DB          085H,'RE-OPEN NON INPUT FILE         '
        DB          085H,'FILE NOT DELETED               '
        DB          085H,'SCAN ON FCB OTHER THAN 4 OR 5  '
        DB          085H,'NEW NAME ALREADY EXISTS        '
        DB          085H,'IMPROPER PHY FUNC TABLE INDEX  '
        DB          085H,'IMPROPER SECTOR LENGTH         '
        DB          085H,'IMPROPER VOLUME FORMAT         '


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Single-sided TOS disk: System transfer
;//
;//////////////////////////////////////////////////////////////////////////////

f_transfer_system:
        ;
        ; Print copying system status message
        ;
        LXI         D,copying_system_str
        LHLD        CO_FCB
        CALL        PUT
        RC


;//////////////////////////////////////

        ;
        ; Prepare to copy system files to formated disk
        ;
        XRA         A
        STA         directory_iterator
        LDA         sys_drive_number
        STA         directory_iterator + 001H
        ;
        ; Scan through directory for files with the system attribute set
        ;
f_check_next_file:
        ;
        ; Look up next file in directory
        ;
        MVI         B,'F'
        LXI         H,directory_iterator
        CALL        NEXTFILE
        JC          f_no_more_files
        SHLD        file_entry_ptr
        ;
        ; Check status byte of file entry
        ;
        MOV         A,M
        ANA         A
        JNZ         f_check_next_file
        CPI         07FH
        JZ          f_transfer_from_disk_complete
        ;
        ; Get file attribute of source file
        ;
        LXI         D,00AH
        DAD         D
        ;
        ; Check file attributes for sys file and not direct-access/format file
        ;
        MOV         A,M
        ANI         ATTR_S
        JZ          f_check_next_file
        MOV         A,M
        ANI         ATTR_X
        JNZ         f_check_next_file
        MOV         A,M
        ANI         ATTR_F
        JNZ         f_check_next_file
        ;
        ; Read filename from file entry
        ;
        LHLD        file_entry_ptr
        INX         H
        LXI         D,file_name
        LXI         B,9
        CALL        COPYSTR
        ;
        ; Print filename from field in file entry
        ;
        LDA         sys_drive_number
        MVI         B,'F'
        LHLD        file_entry_ptr
        INX         H
        CALL        PUTFNAME
        RC
        ;
        ; Copy file
        ;
        CALL        copy_file
        JC          f_operation_aborted
        LXI         D,copied_str
        LHLD        CO_FCB
        CALL        PUT
        RC
        JMP         f_check_next_file


;//////////////////////////////////////

f_no_more_files:
        ANA         A
        STC
        JNZ         f_operation_aborted
f_transfer_from_disk_complete:
        ;
        ; Transfer system done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_SYSTEM
        STA         remaining_option_flags
        LXI         D,format_sys_disk_ok_str
        JMP         f_operation_done


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Single-sided TOS disk: Update label
;//
;//////////////////////////////////////////////////////////////////////////////

f_update_label:
        ;
        ; Check that label file exists on drive
        ;
        LXI         H,label_filename
        LDA         drive_number
        CALL        LOCDIR
        JC          f_operation_aborted
        MOV         A,M
        ANA         A
        JNZ         f_operation_aborted
        ;
        ; Read labelfile datablock from disk
        ;
        LXI         B,0*DISK_TRACK + 26*DISK_SECTOR
        LDA         drive_number
        LXI         H,data_buffer
        CALL        DSRDW
        JC          f_operation_aborted
        ;
        ; Overwrite old label with new label
        ;
        LXI         H,intel_name_str
        LXI         D,data_buffer
        LXI         B,9
        CALL        COPYSTR
        ;
        ; Write changes back to disk
        ;
        LXI         H,data_buffer
        LXI         B,0*DISK_TRACK + 26*DISK_SECTOR
        LDA         drive_number
        CALL        DSWRW
        JC          f_operation_aborted
        ;
        ; Update label done, clear from remaining options and report to user
        ;
        LDA         remaining_option_flags
        ANI         NOT-OPT_LABEL
        STA         remaining_option_flags
        LXI         D,label_changed_str
        JMP         f_operation_done


;//////////////////////////////////////////////////////////////////////////////

intel_name_str:
        DB          NULL,NULL,NULL,NULL,NULL,NULL
        DB          NULL,NULL,NULL

dir_filename:
        DB          'ISIS',NULL,NULL
        DB          'DIR'

label_filename:
        DB          'ISIS',NULL,NULL
        DB          'LAB'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     App-level device driver: Invalid entry
;//
;//////////////////////////////////////////////////////////////////////////////

drive_not_supported:
        MVI         A,ERROR_38
        STC
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines: App-level device driver
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Get the next sector number from interleaved sectors list
        ;
get_next_sector_nr:
        PUSH        H
        LHLD        interleave_list_ptr
        MOV         A,M
        INX         H
        SHLD        interleave_list_ptr
        POP         H
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Make sure drive to be formatted is not the same as system drive
        ;
verify_valid_system_drive:
        LDA         drive_number
        MOV         C,A
        LDA         sys_drive_number
        CMP         C
        RNZ
        LDA         drive_type
        MOV         C,A
        LDA         sys_drive_type
        CMP         C
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Copy one particular file from the current source disk to target disk
        ;
copy_file:
        ;
        ; Make sure to not overwrite system drive during system-transfer
        ;
        CALL        verify_valid_system_drive
        JZ          same_drive_not_supported
        ;
        ; Get reference pointer to block-length of system-device
        ;
        LHLD        SYS_DEVDRV + DD_SELECTED + DD_POINTER
        MVI         D,DD_CL_I_FMT
        MVI         E,DDIF_BLKLEN
        CALL        DEVDRV_FN
        RC
        ;
        ; Get block-length value from reference pointer
        ;
        MOV         E,M
        INX         H
        MOV         D,M
        XCHG
        MOV         E,M
        INX         H
        MOV         D,M
        ;
        ; Reserve space for source-file linking-block buffer
        ;
        LXI         H,data_buffer
        SHLD        src_file_transport + FDT_LNKPTR
        DAD         D
        SHLD        dest_file_transport + FDT_LNKPTR
        ;
        ; Load file-access device-driver with driver for target drive type
        ;
        LDA         drive_type
        MOV         B,A
        LXI         H,FILE_DEVDRV
        CALL        DEVDRV_LD
        RC
        ;
        ; Get reference pointer to block-length of target drive
        ;
        LHLD        FILE_DEVDRV + DD_SELECTED + DD_POINTER
        MVI         D,DD_CL_I_FMT
        MVI         E,DDIF_BLKLEN
        CALL        DEVDRV_FN
        RC
        ;
        ; Get block-length value from reference pointer
        ;
        MOV         E,M
        INX         H
        MOV         D,M
        XCHG
        MOV         E,M
        INX         H
        MOV         D,M
        ;
        ; Reserve space for destination-file linking-block buffer
        ;
        LHLD        dest_file_transport + FDT_LNKPTR
        DAD         D
        SHLD        src_file_transport + FDT_BUFPTR
        SHLD        dest_file_transport + FDT_BUFPTR
        ;
        ; Calculate remaining size of data-buffer
        ;
        MOV         A,L
        CMA
        MOV         E,A
        MOV         A,H
        CMA
        MOV         D,A
        INX         D
        LHLD        BUFLIM
        DAD         D
        ;
        ; Set as data-buffer size of source file data transfrt block
        ;
        SHLD        src_file_transport + FDT_BUFLEN
        ;
        ; Set file-access mode of source and destination files
        ;
        XRA         A               ; TM_INPUT
        STA         src_file_transport + FDT_MODE
        INR         A               ; TM_OUTPUT
        STA         dest_file_transport + FDT_MODE
copy_file_loop:
        ;
        ; Fill buffer with data chunk read from source file
        ;
        LXI         H,src_file_transport
        LDA         sys_drive_type
        MOV         B,A
        LDA         sys_drive_number
        CALL        LD_FILEDATA
        JC          file_copy_done
        ;
        ; Make sure to write as many bytes as was read to destination file
        ;
        LHLD        src_file_transport + FDT_BUFIDX
        SHLD        dest_file_transport + FDT_BUFLEN
        ;
        ; Check for last chunk of data
        ;
        LDA         src_file_transport + FDT_MODE
        ANI         TM_EOF_NEXT
        JZ          copy_file_write_data
        ;
        ; If so, make sure to close destination file after writing last data
        ;
        LDA         dest_file_transport + FDT_MODE
        ORI         TM_CLOSE_NX
        STA         dest_file_transport + FDT_MODE
        ;
        ; Also make sure file is closed with the same attributes as source file
        ;
        LXI         H,src_file_transport + FDT_ATTRIBS
        LXI         D,dest_file_transport + FDT_ATTRIBS
        LXI         B,3
        CALL        COPYSTR
copy_file_write_data:
        ;
        ; Write loaded chunk of data from source file to destination file
        ;
        LXI         H,dest_file_transport
        LDA         drive_type
        MOV         B,A
        LDA         drive_number
        CALL        ST_FILEDATA
        RC
        ;
        ; Copy next chunk of data
        ;
        JMP         copy_file_loop


;//////////////////////////////////////

        ;
        ; Returns zero on success, or carry and error code in A on failure
        ;
file_copy_done:
        ANA         A
        RZ
        STC
        RET


;//////////////////////////////////////

same_drive_not_supported:
        LXI         D,same_sys_disk_str
        LHLD        CO_FCB
        CALL        PUT
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings and data
;//
;//////////////////////////////////////////////////////////////////////////////

interleave_factor_bcd:
        DB          001H
interleave_factor:
        DB          1
interleave_list_ptr:
        DW          00000H
selected_interleave_list_ptr:
        DW          00000H
        DW          00000H
sector_nr:
        DB          0
retry_counter:
        DB          0
track_nr:
        DB          0
        DB          0
remaining_sectors:
        DB          0
option_flags:
        DB          OPT_NONE
remaining_option_flags:
        DB          OPT_NONE
file_entry_ptr:
        DW          00000H


;//////////////////////////////////////

interleave_table:
        DB          1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26
        DB          1,14,2,15,3,16,4,17,5,18,6,19,7,20,8,21,9,22,10,23,11,24,12,25,13,26
        DB          1,10,19,2,11,20,3,12,21,4,13,22,5,14,23,6,15,24,7,16,25,8,17,26,9,18
        DB          1,14,8,21,2,15,9,22,3,16,10,23,4,17,11,24,5,18,12,25,6,19,13,26,7,20
        DB          1,22,17,12,7,2,23,18,13,8,3,24,19,14,9,4,25,20,15,10,5,26,21,16,11,6
        DB          1,14,10,23,6,19,2,15,11,24,7,20,3,16,12,25,8,21,4,17,13,26,9,22,5,18
        DB          1,16,5,20,9,24,13,2,17,6,21,10,25,14,3,18,7,22,11,26,15,4,19,8,23,12
        DB          1,14,11,24,8,21,5,18,2,15,12,25,9,22,6,19,3,16,13,26,10,23,7,20,4,17
        DB          1,4,7,10,13,16,19,22,25,2,5,8,11,14,17,20,23,26,3,6,9,12,15,18,21,24
        DB          1,14,9,22,4,17,12,25,7,20,2,15,10,23,5,18,13,26,8,21,3,16,11,24,6,19
        DB          1,20,13,6,25,18,11,4,23,16,9,2,21,14,7,26,19,12,5,24,17,10,3,22,15,8
        DB          1,14,12,25,10,23,8,21,6,19,4,17,2,15,13,26,11,24,9,22,7,20,5,18,3,16
        DB          1,3,5,7,9,11,13,15,17,19,21,23,25,2,4,6,8,10,12,14,16,18,20,22,24,26
        DB          1,14,3,16,5,18,7,20,9,22,11,24,13,26,2,15,4,17,6,19,8,21,10,23,12,25
        DB          1,8,15,22,3,10,17,24,5,12,19,26,7,14,21,2,9,16,23,4,11,18,25,6,13,20
        DB          1,14,6,19,11,24,3,16,8,21,13,26,5,18,10,23,2,15,7,20,12,25,4,17,9,22
        DB          1,24,21,18,15,12,9,6,3,26,23,20,17,14,11,8,5,2,25,22,19,16,13,10,7,4
        DB          1,14,4,17,7,20,10,23,13,26,3,16,6,19,9,22,12,25,2,15,5,18,8,21,11,24
        DB          1,12,23,8,19,4,15,26,11,22,7,18,3,14,25,10,21,6,17,2,13,24,9,20,5,16
        DB          1,14,5,18,9,22,13,26,4,17,8,21,12,25,3,16,7,20,11,24,2,15,6,19,10,23
        DB          1,6,11,16,21,26,5,10,15,20,25,4,9,14,19,24,3,8,13,18,23,2,7,12,17,22
        DB          1,14,7,20,13,26,6,19,12,25,5,18,11,24,4,17,10,23,3,16,9,22,2,15,8,21
        DB          1,18,9,26,17,8,25,16,7,24,15,6,23,14,5,22,13,4,21,12,3,20,11,2,19,10
        DB          1,14,13,26,12,25,11,24,10,23,9,22,8,21,7,20,6,19,5,18,4,17,3,16,2,15
        DB          1,26,25,24,23,22,21,20,19,18,17,16,15,14,13,12,11,10,9,8,7,6,5,4,3,2


;//////////////////////////////////////

directory_iterator:
        DB          FALSE
        DB          0
        DW          dir_file_linking_block_buffer
        DW          dir_file_data_buffer
        DW          00000H
        DW          00000H
        DW          0*DISK_TRACK + 0*DISK_SECTOR

src_file_transport:
        DB          000H
        DW          00000H
        DW          00000H
        DW          0
        DW          0
        DW          00000H
        DW          00000H
        DW          0
        DW          file_name
        DB          ATTR_NONE,ATTR_NONE,ATTR_NONE
        DW          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          00000H

dest_file_transport:
        DB          000H
        DW          00000H
        DW          00000H
        DW          0
        DW          0
        DW          00000H
        DW          00000H
        DW          0
        DW          file_name
        DB          ATTR_NONE,ATTR_NONE,ATTR_NONE
        DW          0
        DW          0
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          0*DISK_TRACK + 0*DISK_SECTOR
        DW          00000H


;//////////////////////////////////////

rewrite_filesys_prompt_str:
        DB          'RE-FORMATTING DESIRED? (Y/N): ',CR
non_sys_disk_str:
        DB          'NON-SYSTEM DISKETTE CREATED, MORE? (Y/N): ',CR
format_sys_disk_ok_str:
        DB          'SYSTEM DISKETTE CREATED, MORE? (Y/N): ',CR
same_sys_disk_str:
        DB          'SYSTEM DISKETTE FORMATTING ON SINGLE UNIT NOT ALLOWED',CR
copying_system_str:
        DB          'COPYING SYSTEM FILES',CR
label_changed_str:
        DB          'VOLUME LABEL CHANGED, MORE? (Y/N): '
newline_str:
        DB          CR
label_not_found_str:
        DB          'LABEL NOT FOUND',CR
operation_aborted_str:
        DB          'OPERATION ABORTED, MORE? (Y/N): ',CR
disk_rejected_str:
        DB          'DISKETTE REJECTED, MORE? (Y/N): ',CR
disk_init_part_done_str:
        DB          'DISKETTE INITIALIZED',CR
disk_init_done_str:
        DB          'DISKETTE INITIALIZED, MORE? (Y/N): ',CR
disk_init_prompt_str:
        DB          'INITIALIZE DISKETTE IN DRIVE 0? (Y/N): ',CR
disk_format_prompt_str:
        DB          'FORMATTING DISKETTE IN DRIVE 0? (Y/N): ',CR
copied_str:
        DB          ' COPIED',CR


;//////////////////////////////////////

file_name:
        DS          9

dir_file_linking_block_buffer:
        DS          256
dir_file_data_buffer:
        DS          256


;//////////////////////////////////////

welcome_str:
        DB          'TDV 2100 VOLUME INITIALIZATION, V.2.0',CR


;//////////////////////////////////////

app_device_drivers:
        DB          'D'
        DB          003H
        DW          dsdd_disk_entry
        DB          'F'
        DB          003H
        DW          sssd_disk_entry
        DB          'I'
        DB          002H
        DW          drive_not_supported
        DB          'J'
        DB          002H
        DW          drive_not_supported
        DB          NULL


;//////////////////////////////////////

sp_backup:
        DW          00000H
args_str_char_ptr:
        DW          00000H

sys_drive_number:
        DB          0
drive_number:
        DB          0
sys_drive_type:
        DB          NULL
drive_type:
        DB          NULL

data_buffer:


;//////////////////////////////////////////////////////////////////////////////
;//
;//     TOS-II application-level device driver entry
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         APP_DEVDRV
        DW          app_device_drivers
        DW          4
