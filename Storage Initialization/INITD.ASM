;//////////////////////////////////////////////////////////////////////////////
;//
;//     INITD - Initialize floppy disk for use (low-level formating)
;//
;//         Extra parameters:
;//
;//             [$:<Tn>:[,<interleave>]]
;//
;//                 Tn          Drive type and number, default :J0:
;//                 interleave  Sector interleave factor (default 1)
;//
;//                 Drive type T:
;//                     J       Floppy (DSDD, 26 256-byte sectors per track)
;//                     K       Floppy (DSDD, 8 1024-byte sectors per track)
;//
;//                 Drive number n:
;//                     0-3
;//
;//
;//         Prepares a floppy disk drive from scratch, writing out the low-level
;//         address marks and sectors. This will need to be run before an
;//         unformatted disk can be used.
;//
;//         The content is always a dummy IBM 3740 file-directory in EBCDIC with a
;//         dummy file called DATA on the first index, and deleted files named
;//         DATAn for the remaining file indices, where n is the record number. If
;//         the disk is to be used with TOS-II format (drive type :Dn:), then
;//         FORMAT will need to be run on the disk after INITD is done.
;//
;//         If no drive has been specified, there will be a a prompt before the
;//         initialization starts, giving ample time to swap from a work-disk to
;//         the new disk to be initialized. If a drive, on the other hand, has been
;//         specified, the initialization will start instantly, even if the drive
;//         is the same as the system drive. After the end of initialization, when
;//         returning to TOS, a similar prompt will ask the user if they want to
;//         initialize more disks before returning to TOS.
;//
;//         During the disk initialization process, the tracks are written starting
;//         with track 0 and ending with track 77. A track is written in a single
;//         revolution, and then verified by reading the whole track. The data read
;//         is then compared with what was initially written. In the case of any
;//         mismatch, the track will be read and compared up to 5 times in order to
;//         try to get at least one good read. If not successfull in any of these,
;//         the entire track will be re-written and re-verified up to 5 times.
;//
;//
;//         NOTE: Relies on special features of XMON/F revision 0 for the error-
;//               handling. This will not work right on later revisions.
;//
;//
;//         Changelog:
;//
;//             Early-a: Entry at 0xEAF8
;//
;//                 -> First version I have
;//                 -> Has a bug where the verficiation read-attempt count is not
;//                    set at the start of the track-verification process
;//                 -> Has a bug where software-autoscroll is not invoked if it
;//                    should have been
;//                 -> Has a bug where any failure will not try to reload TOS when
;//                    exiting the program, resulting in instability and/or crashes
;//                 -> Introduces a bug where the number in the name of the deleted
;//                    file indices of the file-directory is not properly converted
;//                    to EBCDIC numbers
;//                 -> Introduces a bug where the last character of the label
;//                    record is a T, not W as expected
;//
;//             Early-b: Entry at 0x8000
;//
;//                 -> Requires at least 32KB RAM, instead of only 16KB
;//                 -> Allows for spaces before drive-type DCB_COMMAND line argument
;//                 -> Adds default drive, in case no drive is specified
;//                 -> Recognizes drive type F, adding interlacing sector-order
;//                 -> Only prints startup-prompt once, instead of also after each
;//                    invalid input
;//                 -> Number of max write-attempts per track reduced from 20 to 5
;//                 -> Fixes the verification attempt-countdown bug from v1.3,
;//                    setting the count for maximum number of read-attempts to 5
;//                 -> Adds prompt to insert a system disk after initialization is
;//                    done if drive 0 was used
;//                 -> Flushes excess input if invalid parameters
;//                 -> Fixes the software-autoscroll bug from v1.3
;//
;//             Early-c: Entry at 0x8000
;//
;//                 -> Recognizes new drive type J
;//
;//             v1.7: Entry at 0x8000
;//
;//                 -> Reverts the change from version early-c
;//                 -> Version ID written to 0x2700
;//                 -> Fixes the filename bug from the early versions
;//                 -> Writes a blank volume label instead of 'IBMIRD'
;//                 -> Prompts the user for more disks to initialize at end
;//                 -> Introduces a bug causing the 'Operation Aborted' status
;//                    message to never print
;//
;//             v1.8: Entry at 0x8000
;//
;//                 -> Re-introduces drive type J
;//                 -> Uses CI device file instead of XMON API for input at the
;//                    initial prompt, as well as any input other than Y aborts
;//                 -> Does a full boot when reloading system, not just a forced
;//                    return to TOS using the TOS API
;//                 -> Prints status message before reloading system on exit
;//                 -> Fixes the label-record bug from the Early versions
;//
;//             v1.9: Entry at 0x8000
;//
;//                 -> Will no longer automatically abort if drive not ready at the
;//                    start of the initalization, a second prompt for putting in a
;//                    disk will be provided instead. Continuing from this prompt
;//                    will go on with the initialization no matter if the drive is
;//                    ready or not.
;//                 -> Flushes excess input after 'Again?' prompt from v1.7,
;//                    allowing for longer answers such as 'yes' and 'no'
;//                 -> Will re-prompt for system disk if the floppy disk drive is
;//                    not ready when trying to load the system
;//
;//             vJ1/-2: Entry at 0x4000
;//
;//                 -> Rename from INIT to INITD
;//                 -> No longers stores a signature at 0x2700
;//                 -> Total rewrite to handle double-sided double-density formats
;//                 -> Uses XMON/F and the double-density floppy-disk drive
;//                    controller for low-level formatting, no longer supports the
;//                    older single-sided floppy-disk drive controller
;//                 -> No longer supports formatting single-sided formats
;//                 -> Supports user-specified sector interleave factors
;//                 -> Adds a bug where an interleave factor between 16-19 will be
;//                    rejected for drive type J
;//                 -> Adds a bug where the init-another prompt will always quit
;//                    the program, regardless of choice
;//                 -> Adds a possible bug where the wrong error is checked for in
;//                    the case of checksum error
;//                 -> Adds a bug where the uppercase function includes two more
;//                    characters after z
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; Flag values
;
TRUE        EQU     1           ; Boolean True

;
; ASCII control characters
;
ETX         EQU     003H        ; End of text
BEL         EQU     007H        ; Bell (short beep)
LF          EQU     00AH        ; Line Feed
ROLUP       EQU     00CH        ; Scroll screen up one row
CR          EQU     00DH        ; Cartridge return

;
; EBCDIC characters
;
EBCDIC_NULL EQU     000H        ; EBCDIC null character
EBCDIC_SPCE EQU     040H        ; EBCDIC character Space
EBCDIC_A    EQU     0C1H        ; EBCDIC character A
EBCDIC_B    EQU     0C2H        ; EBCDIC character B
EBCDIC_D    EQU     0C4H        ; EBCDIC character D
EBCDIC_E    EQU     0C5H        ; EBCDIC character E
EBCDIC_H    EQU     0C8H        ; EBCDIC character H
EBCDIC_I    EQU     0C9H        ; EBCDIC character I
EBCDIC_L    EQU     0D3H        ; EBCDIC character L
EBCDIC_M    EQU     0D4H        ; EBCDIC character M
EBCDIC_O    EQU     0D6H        ; EBCDIC character O
EBCDIC_P    EQU     0D7H        ; EBCDIC character P
EBCDIC_R    EQU     0D9H        ; EBCDIC character R
EBCDIC_T    EQU     0E3H        ; EBCDIC character T
EBCDIC_V    EQU     0E5H        ; EBCDIC character V
EBCDIC_W    EQU     0E6H        ; EBCDIC character W
EBCDIC_0    EQU     0F0H        ; EBCDIC character 0
EBCDIC_1    EQU     0F1H        ; EBCDIC character 1
EBCDIC_2    EQU     0F2H        ; EBCDIC character 2
EBCDIC_3    EQU     0F3H        ; EBCDIC character 3
EBCDIC_4    EQU     0F4H        ; EBCDIC character 4
EBCDIC_5    EQU     0F5H        ; EBCDIC character 5
EBCDIC_6    EQU     0F6H        ; EBCDIC character 6
EBCDIC_7    EQU     0F7H        ; EBCDIC character 7
EBCDIC_8    EQU     0F8H        ; EBCDIC character 8

;
; XMON system calls
;
TTI         EQU     00040H      ; Console input
TTO         EQU     00043H      ; Console output
ERR         EQU     0004FH      ; Throw an error
DCAL        EQU     00058H      ; Reset disk drive
DSKOPW      EQU     00067H      ; Do direct disk operation with wait

;
; XMON and TOS system data
;
ROLLSW      EQU     0271FH      ; Cursor line number if no hardware autoscroll

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer

;
; TOS Errors
;
ERROR_26    EQU     026H        ; IMPROPER PARAMETER

;
; DSDD floppy disk controller Disk Control Block structure
;
DCB_DRVPAR  EQU     002H        ; Drive parameters
DCB_COMMAND EQU     003H        ; Command
DCB_TRKPAR  EQU     004H        ; Track parameters
DCB_BUFPTR  EQU     007H        ; Data buffer pointer
DCB_PARITY  EQU     00BH        ; Parity check

;
; DSDD floppy disk controller DCB commands
;
DCB_CMD_TRK EQU     020H        ; Command: Track-based
DCB_CT_WRTE EQU     003H        ; Track-based command: Write entire track
DCB_CT_STEP EQU     009H        ; Track-based command: Relative step
DCB_CT_READ EQU     00CH        ; Track-based command: Read entire track

;
; DSDD floppy disk controller DCB relative step track parameters
;
DCB_SDIR_UP EQU     010H        ; Step up
DCB_SDIR_DN EQU     000H        ; Step down

;
; Track data patterns
;
COUNT       EQU     00001H      ; Pattern count bitshift factor
PATTERN     EQU     00100H      ; Byte pattern bitshift factor



;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         04000H
start:
        ;
        ; Set up buffer pointers in Disk Control Blocks
        ;
        LXI         D,track_pattern_buffer
        LXI         H,format_track_dcb + DCB_BUFPTR
        MOV         M,D
        INX         H
        MOV         M,E
        LXI         D,verification_buffer
        LXI         H,read_track_dcb + DCB_BUFPTR
        MOV         M,D
        INX         H
        MOV         M,E


;//////////////////////////////////////

        ;
        ; Peek at the next byte of the command line arguments input
        ;
        LHLD        CI_FCB
        INX         H
        INX         H
        MOV         E,M         ; CI_FCB + FCB_BUFIDX
        INX         H
        MOV         D,M
        INX         H
        INX         H
        INX         H
        MOV         C,M         ; CI_FCB + FCB_BUFPTR
        INX         H
        MOV         B,M
        XCHG
        DAD         B
        DCX         H
        MOV         A,M
        ;
        ; Use defaults if no cli args have been given
        ;
        CPI         CR
        JZ          run_default_init_prompt
        ;
        ; Skip any initial whitespace in command-line arguments
        ;
prune_initial_spaces_loop:
        LHLD        CI_FCB
        CALL        INCHAR
        JC          quit_program
        CPI         ' '
        JZ          prune_initial_spaces_loop
        ;
        ; Also use defaults if arguments is nothing but whitespace
        ;
        CPI         CR
        JZ          run_default_init_prompt
        ;
        ; Parse drive designator from command line arguments, if present
        ;
        CPI         ':'
        JNZ         parse_interleave_arg
        CALL        INCHAR
        JC          quit_program
        CALL        to_uppercase
        CPI         'J'
        JNZ         drive_type_k_check
        MVI         A,1
        STA         sector_size
        JMP         sector_layout_set

drive_type_k_check:
        CPI         'K'
        JNZ         invalid_drive
        MVI         A,3
        STA         sector_size
sector_layout_set:
        CALL        INCHAR
        JC          quit_program
        SUI         '0'
        JC          invalid_drive
        CPI         4
        JNC         invalid_drive
        STA         drive_number
        CALL        INCHAR
        JC          quit_program
        CPI         ':'
        JNZ         invalid_drive
        ;
        ; Check if more command line arguments have been provided
        ;
        CALL        INCHAR
        JC          quit_program
        CPI         ','
        JNZ         verify_args_end
        ;
        ; Skip any whitespace between the arguments
        ;
prune_inter_arg_spaces_loop:
        CALL        INCHAR
        JC          quit_program
        CPI         ' '
        JZ          prune_inter_arg_spaces_loop


;//////////////////////////////////////

        ;
        ; Parse sector interleave command line argument
        ;
parse_interleave_arg:
        ;
        ; First digit has to be somewhere from 1 to 9, inclusive
        ;
        SUI         '0'+1
        JC          invalid_interleave_factor
        MOV         B,A
        INR         B
        CPI         9
        JNC         invalid_interleave_factor
        ;
        ; If digit greated than 2, there can't be a second digit
        ;
        CPI         2
        JNC         interleave_arg_end
        ;
        ; Check for a second digit
        ;
        CALL        INCHAR
        JC          quit_program
        CPI         CR
        JZ          use_single_digit_interleave
        CPI         ' '
        JZ          interleave_arg_end
        ;
        ; If so, check that the second digit is from 0 to 5, inclusive
        ;
        SUI         '0'
        JC          invalid_interleave_factor
        CPI         6
        JNC         invalid_interleave_factor
        ;
        ; Combine two digits of interleave factor argument to a bytevalue
        ;
        MOV         C,A
        CALL        add_next_bcd_digit
        JMP         interleave_factor_ready


;//////////////////////////////////////

        ;
        ; No second digit of sector interleave argument
        ;
interleave_arg_end:
        ;
        ; Flush whitespaces and validate that there are no more arguments
        ;
prune_post_arg_spaces_loop:
        CALL        INCHAR
        JC          quit_program
        CPI         ' '
        JZ          prune_post_arg_spaces_loop
        CPI         CR
        JNZ         invalid_interleave_factor
        ;
        ; Use single-digit interleave factor
        ;
use_single_digit_interleave:
        MOV         A,B
        JMP         interleave_factor_ready


;//////////////////////////////////////

        ;
        ; Flush whitespaces and validate that there are no more arguments
        ;
prune_end_arg_spaces_loop:
        CALL        INCHAR
        JC          quit_program
verify_args_end:
        CPI         ' '
        JZ          prune_end_arg_spaces_loop
        CPI         CR
        JNZ         invalid_drive


;//////////////////////////////////////

use_default_interleave:
        ;
        ; Set default sector interleave factor to 1
        ;
        MVI         A,1
interleave_factor_ready:
        ;
        ; Store final sector interleave factor
        ;
        STA         interleave_factor
        STA         ibm_physical_rec_sequence
        ;
        ; Check if drive type has been set, use default drive type if not
        ;
        LDA         sector_size
        ORA         A
        JM          run_default_init_prompt
        ;
        ; Check drive-type for type J or K
        ;
        CPI         1
        JZ          j_select_interleave_list
        ;
        ; If type K, verify sector interleave factor is within 8
        ;
        LDA         interleave_factor
        CPI         8
        JNC         invalid_interleave_factor
        ;
        ; Calculate index to selected sector interleave table
        ;
        LXI         H,k_interleave_lists
        MVI         D,000H
        DCR         A
        ORA         A
        RAL
        RAL
        RAL
        MOV         E,A
        JMP         interleave_list_index_ready

j_select_interleave_list:
        ;
        ; Calculate index to selected sector interleave table
        ;
        LDA         interleave_factor
        LXI         H,j_interleave_lists
        DCR         A
        CALL        j_get_index_to_interleave_list
interleave_list_index_ready:
        ;
        ; Set pointer to start of selected interleave list
        ;
        DAD         D
        SHLD        interleave_list_start_ptr
        JMP         prepare_format_type


;//////////////////////////////////////

        ;
        ; Prompt user before starting with default options
        ;
run_default_init_prompt:
        ;
        ; Prompt the user so they have time to change disk on drive 0
        ;
        LXI         D,welcome_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        JC          quit_program
init_start_prompt:
        CALL        TTI
        CALL        to_uppercase
        ;
        ; Validate prompt input
        ;
        CPI         'Y'
        JZ          valid_init_start_ptompt
        CPI         'N'
        JNZ         init_start_prompt
valid_init_start_ptompt:
        ;
        ; Echo prompt selection
        ;
        MOV         C,A
        CALL        TTO
        LXI         D,newline_str
        CALL        PUT
        JC          quit_program
        MOV         A,C
        ;
        ; Check prompt selection
        ;
        CPI         'Y'
        JZ          set_default_options
        LXI         D,operation_interrupted_str
        LHLD        CO_FCB
        CALL        PUT
        JMP         quit_program


;//////////////////////////////////////

        ;
        ; Make sure all default options will be set to :J0:
        ;
set_default_options:
        MVI         A,1
        STA         sector_size
        SUB         A
        STA         drive_number
        JMP         use_default_interleave


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Set up data-patterns according to format type chosen
        ;
prepare_format_type:
        ;
        ; Check for drive type J or K
        ;
        LDA         sector_size
        CPI         1
        JZ          format_first_track_h0
        ;
        ; If drive type K, update sector-length char of IBM-3740 file entries
        ;
        LXI         H,k_fm_dumy_file_record_pattern
        SHLD        first_track_pattern_set + 7*2
        MVI         A,18
        LXI         D,k_deleted_file_record_pattern
        LXI         H,first_track_pattern_set + 8*2
k_set_next_ibm_file_sec_len:
        MOV         M,E
        INX         H
        MOV         M,D
        INX         H
        DCR         A
        JNZ         k_set_next_ibm_file_sec_len
        ;
        ; Update IBM-3740 label-entry to define 1024-byte sectors
        ;
        LXI         H,fm_label_record_pattern+ 1 + 15*2 + 1
        MVI         M,EBCDIC_3
        ;
        ; Change empty-sector data pattern to be 1024 bytes long
        ;
        MVI         A,004H
        LXI         H,mfm_empty_sector_pattern + 1 + 3*2
k_extend_sector_data_loop:
        MVI         M,255
        INX         H
        INX         H
        DCR         A
        JNZ         k_extend_sector_data_loop
        ;
        ; Extend Gap3
        ;
        LXI         H,mfm_empty_sector_pattern + 1 + 9*2
        MVI         M,116


;//////////////////////////////////////

        ;
        ; Set up and write first head of first track, 26 128-byte FM sectors
        ;
format_first_track_h0:
        ;
        ; Update IBM-3740 label-entry with sector interleave order
        ;
        LDA         ibm_physical_rec_sequence
        CALL        bcd_byte_to_ebcdic
        LXI         H,fm_label_record_pattern + 1 + 16*2 + 1
        MOV         M,B
        INX         H
        INX         H
        MOV         M,C
        ;
        ; Set up variables to build the low-level format pattern in buffer
        ;
        LXI         H,j_interleave_lists + 0*26
        SHLD        interleave_list_ptr
        XRA         A
        STA         track_nr
        LXI         H,first_track_pattern_set
        SHLD        data_mark_pattern_list_ptr
        LXI         D,track_pattern_buffer
        ;
        ; Start by adding gap4a + index-mark + gap1 to low-level pattern buffer
        ;
        LXI         H,fm_track_header_pattern
        CALL        unpack_pattern_to_buffer
add_next_track_zero_h0_sector:
        ;
        ; Add address-mark + gap2 for next sector, updating the sector number
        ;
        CALL        get_next_sector_number
        STA         sector_header_pattern + 1 + 5*2 + 1
        LXI         H,sector_header_pattern
        CALL        unpack_pattern_to_buffer
        ;
        ; Fetch pointer to next pattern to use for data-mark
        ;
        PUSH        D
        LHLD        data_mark_pattern_list_ptr
        MOV         E,M
        INX         H
        MOV         D,M
        INX         H
        SHLD        data_mark_pattern_list_ptr
        XCHG
        POP         D
        ;
        ; Add selected data-mark + gap3, if this is not a file record sector...
        ;
        LDA         sector_number
        CPI         9
        JNC         track_zero_h0_set_data_file_nr
        CALL        unpack_pattern_to_buffer
        JMP         track_zero_h0_sector_done

track_zero_h0_set_data_file_nr:
        ;
        ; ... otherwise update number (EBCDIC) of filename in pattern...
        ;
        LXI         B,1 + 11*2 + 1
        PUSH        H
        DAD         B
        CALL        bcd_byte_to_ebcdic
        MOV         M,B
        INX         H
        INX         H
        MOV         M,C
        POP         H
        ;
        ; ... then add selected data-mark + gap3 for file record
        ;
        CALL        unpack_pattern_to_buffer
        LXI         H,deleted_file_end_pattern
        CALL        unpack_pattern_to_buffer
track_zero_h0_sector_done:
        ;
        ; Check if this is the last sector in the track
        ;
        LDA         sector_number
        CPI         26
        JC          add_next_track_zero_h0_sector
        ;
        ; Add gap4b to finalize pattern
        ;
        LXI         H,fm_track_end_padding_pattern
        CALL        unpack_pattern_to_buffer
        ;
        ; Reset drive and format first head of first track
        ;
        LDA         drive_number
        CALL        DCAL
        XRA         A
        MOV         B,A
        MOV         C,A
        CALL        write_next_low_level_track
        JC          operation_aborted


;//////////////////////////////////////

        ;
        ; Set up and write second head of first track, 26 256-byte MFM sectors
        ; Activate mfm-style markers in address marks
        ;
        MVI         A,3
        STA         sector_header_pattern + 1 + 1*2
        STA         j_deleted_file_record_pattern + 1 + 1*2
        STA         k_deleted_file_record_pattern + 1 + 1*2
        ;
        ; Set mfm-style preamble length in address marks
        ;
        MVI         A,12
        STA         sector_header_pattern + 1 + 0*2
        STA         j_deleted_file_record_pattern + 1 + 0*2
        STA         k_deleted_file_record_pattern + 1 + 0*2
        ;
        ; Set mfm-style length of gap2 and gap3 in address marks
        ;
        LXI         H,22*COUNT + 04EH*PATTERN
        SHLD        sector_header_pattern + 1 + 8*2
        MVI         L,54
        SHLD        deleted_file_end_pattern + 1 + 1*2
        ;
        ; Update mfm gap4 length if 1024-byte sectors
        ;
        LDA         sector_size
        CPI         1
        JZ          gap4_length_ready
        MVI         A,144
        STA         mfm_track_end_padding_pattern + 1 + 2*2
gap4_length_ready:
        ;
        ; Do 1:1 sector interleave with 26 sectors for first track second head
        ;
        LXI         H,j_interleave_lists + 0*26
        SHLD        interleave_list_ptr
        ;
        ; Point to pattern-list with deleted file entries
        ;
        LXI         H,first_track_pattern_set + 8*2
        MOV         E,M
        INX         H
        MOV         D,M
        XCHG
        SHLD        current_sector_pattern_ptr
        ;
        ; Set sector head number and sector length for first track second head
        ;
        LXI         H,sector_header_pattern + 1 + 4*2 + 1
        MVI         M,1
        LXI         H,sector_header_pattern + 1 + 6*2 + 1
        MVI         M,1
        ;
        ; Start by adding gap4a + index-mark + gap1 to low-level pattern buffer
        ;
        LXI         D,track_pattern_buffer
        LXI         H,mfm_track_header_pattern
        CALL        unpack_pattern_to_buffer
add_next_track_zero_h1_sector:
        ;
        ; Add address-mark + gap2 for next sector, updating the sector number
        ;
        CALL        get_next_sector_number
        STA         sector_header_pattern + 1 + 5*2 + 1
        LXI         H,sector_header_pattern
        CALL        unpack_pattern_to_buffer
        ;
        ; Update number (EBCDIC) of first filename in pattern
        ;
        LDA         sector_number
        CALL        get_h1_ibm_file_record_nr
        CALL        set_ibm_file_record_nr
        ;
        ; Add data-mark for first file record in sector, without CRC and gap3
        ;
        CALL        unpack_pattern_to_buffer
        ;
        ; Update number (EBCDIC) of second filename in pattern
        ;
        LDA         sector_number
        CALL        get_h1_ibm_file_record_nr
        INR         A
        CALL        set_ibm_file_record_nr
        ;
        ; Append data only for second file record in sector (no new data-mark)
        ;
        MOV         A,M
        LXI         B,3*2
        DAD         B
        MOV         B,M
        PUSH        H
        PUSH        B
        SUI         3
        MOV         M,A
        CALL        unpack_pattern_to_buffer
        ;
        ; Append CRC and gap3 to complete 256-byte data-mark
        ;
        POP         B
        POP         H
        MOV         M,B
        LXI         H,deleted_file_end_pattern
        CALL        unpack_pattern_to_buffer
        ;
        ; Check if this is the last sector in the track
        ;
        LDA         sector_number
        CPI         26
        JC          add_next_track_zero_h1_sector
        ;
        ; Add gap4b to finalize pattern
        ;
        LXI         H,mfm_track_end_padding_pattern
        CALL        unpack_pattern_to_buffer
        JMP         track_zero_h1_track_done


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Get IBM-3740 filename record number on head one from sector number
        ;
get_h1_ibm_file_record_nr:
        DCR         A
        ADD         A
        ADI         26
        INR         A
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Set IBM-3740 filename number in current sector pattern to be unpacked
        ;
set_ibm_file_record_nr:
        LHLD        current_sector_pattern_ptr
        LXI         B,1 + 11*2 + 1
        DAD         B
        CALL        bcd_byte_to_ebcdic
        MOV         M,B
        INX         H
        INX         H
        MOV         M,C
        LHLD        current_sector_pattern_ptr
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Write track zero head 1 to disk
        ;
track_zero_h1_track_done:
        MVI         A,TRUE
        MVI         B,1
        MVI         C,1
        CALL        write_next_low_level_track
        JC          operation_aborted


;//////////////////////////////////////

        ;
        ; Set up and write remaining tracks with selected format, MFM encoding
        ; Use selected sector interleave factor
        ;
        CALL        reset_interleave_iterator
        SHLD        interleave_list_ptr
        ;
        ; Set sector size in sector id address marks
        ;
        LDA         sector_size
        CPI         1
        JZ          sector_size_ready
        LXI         H,sector_header_pattern + 1 + 6*2 + 1
        MVI         M,3
sector_size_ready:
        ;
        ; Unpack empty sectors in track data
        ;
        LXI         D,track_pattern_buffer + 146
unpack_next_empty_sector:
        CALL        get_next_sector_number
        STA         sector_header_pattern + 1 + 5*2 + 1
        LXI         H,sector_header_pattern
        CALL        unpack_pattern_to_buffer
        LXI         H,mfm_empty_sector_pattern
        CALL        unpack_pattern_to_buffer
        LDA         sector_number
        CPI         8
        JC          unpack_next_empty_sector
        LDA         sector_size
        CPI         3
        JZ          all_empty_sectors_unpacked
        LDA         sector_number
        CPI         26
        JC          unpack_next_empty_sector
all_empty_sectors_unpacked:
        ;
        ; Unpack Gap4 of track
        ;
        LXI         H,mfm_track_end_padding_pattern
        CALL        unpack_pattern_to_buffer
        ;
        ; Advance to next track and update all sector id address marks
        ;
        LXI         H,track_nr
        INR         M
        LHLD        interleave_list_start_ptr
        SHLD        interleave_list_ptr
        LDA         sector_size
        CPI         1
        JZ          type_j_sector_id_marks
        MVI         C,3
        MVI         B,8
        LXI         D,1158
        JMP         ready_to_update_sector_id_marks

type_j_sector_id_marks:
        MVI         C,1
        MVI         B,26
        LXI         D,328
ready_to_update_sector_id_marks:
        CALL        update_sector_id_marks
        ;
        ; Write all remaining tracks to disk
        ;
init_next_track:
        MVI         A,TRUE
        MVI         B,2
        CALL        write_next_low_level_track
        JC          operation_aborted
        LDA         track_nr
        INR         A
        CPI         77
        JZ          operation_completed
        STA         track_nr
        JMP         init_next_track


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; New disk ready, prompt used if they want to prepare more disks
        ;
operation_completed:
        LXI         D,operation_completed_str
        CALL        print_str
        ;
        ; Prompt used if they want to prepare more disks
        ;
        LXI         D,more_disks_prompt_str
        LHLD        CO_FCB
        CALL        PUTSTR
        JC          quit_program
init_again_prompt:
        CALL        TTI
        CALL        to_uppercase
        CPI         'Y'
        JZ          parse_init_again_prompt
        CPI         'N'
        JNZ         init_again_prompt
parse_init_again_prompt:
        MOV         C,A
        CALL        TTO
        LXI         D,newline_str
        CALL        PUT
        JC          quit_program
        MOV         A,C
        CPI         'N'
        JZ          all_done
        JMP         all_done


;//////////////////////////////////////

        ;
        ; Quit program without error
        ;
all_done:
        ORA         A
        JMP         quit_program


;//////////////////////////////////////////////////////////////////////////////

invalid_drive:
        LXI         D,invalid_drive_str
        CALL        flush_input_and_print
        JMP         quit_program


;//////////////////////////////////////

invalid_interleave_factor:
        LXI         D,invalid_sector_sequence_str
        CALL        flush_input_and_print
        JMP         quit_program


;//////////////////////////////////////

operation_aborted:
        LXI         D,operation_aborted_str
        CALL        print_str


;//////////////////////////////////////

        ;
        ; Quit program
        ;
quit_program:
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Flush any pending input from console, and then print string
        ;
flush_input_and_print:
        CPI         CR
        JZ          print_tos_str
        LHLD        CI_FCB
        CALL        INCHAR
        RC
        JMP         flush_input_and_print


;//////////////////////////////////////

        ;
        ; Print string to console
        ;
print_tos_str:
        LHLD        CO_FCB
        CALL        PUT
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Write low-level track data to disk
        ;
write_next_low_level_track:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        D
        PUSH        H
        ;
        ; Construct drive parameter byte: Check double-density flag from A...
        ;
        ORA         A
        JZ          density_bit_ready
        ;
        ; ... if set apply double-density bit
        ;
        MVI         A,080H
density_bit_ready:
        MOV         H,A
        ;
        ; Apply sector length bits from C
        ;
        MOV         A,C
        RAL
        RAL
        RAL
        RAL
        ORA         H
        MOV         H,A
        ;
        ; Check for anything else than head-1-only in write type flag B...
        ;
        MOV         A,B
        ORA         A
        JZ          first_head_nr_ready
        SBI         2
        JZ          first_head_nr_ready
        ;
        ; ... if not, apply head-1 bit here
        ;
        MVI         A,008H
        ORA         H
        MOV         H,A
first_head_nr_ready:
        ;
        ; Apply drive number bits
        ;
        LDA         drive_number
        ORA         H
        ;
        ; Drive parameter byte ready, store to Disk Control Blocks
        ;
        LXI         H,format_track_dcb + DCB_DRVPAR
        MOV         M,A
        LXI         H,read_track_dcb + DCB_DRVPAR
        MOV         M,A
        MOV         D,A
        ;
        ; Store track number parameter byte to Disk Control Blocks
        ;
        LDA         track_nr
        LXI         H,format_track_dcb + DCB_TRKPAR
        MOV         M,A
        LXI         H,read_track_dcb + DCB_TRKPAR
        MOV         M,A
        XRA         D
        MOV         D,A
        ;
        ; Add command byte to Format Disk Control Block parity check byte
        ;
        LXI         H,format_track_dcb + DCB_COMMAND
        MOV         A,M
        XRA         D
        ;
        ; Add buffer pointer to Format Disk Control Block parity check byte
        ;
        LXI         H,format_track_dcb + DCB_BUFPTR
        MOV         E,M
        XRA         E
        INX         H
        MOV         E,M
        XRA         E
        ;
        ; Store updated parity check byte of Format Disk Control Block
        ;
        LXI         H,format_track_dcb + DCB_PARITY
        MOV         M,A
        ;
        ; Add command byte to Readback Disk Control Block parity check byte
        ;
        LXI         H,read_track_dcb + DCB_COMMAND
        MOV         A,M
        XRA         D
        ;
        ; Add buffer pointer to Readback Disk Control Block parity check byte
        ;
        LXI         H,read_track_dcb + DCB_BUFPTR
        MOV         E,M
        XRA         E
        INX         H
        MOV         E,M
        XRA         E
        ;
        ; Store updated parity check byte of Readback Disk Control Block
        ;
        LXI         H,read_track_dcb + DCB_PARITY
        MOV         M,A


;//////////////////////////////////////

        ;
        ; Prepare to write track to disk
        ;
write_next_head:
        ;
        ; Track zero has all id fields preset, so no need to update them here
        ;
        LDA         track_nr
        ORA         A
        JZ          write_track_data
        ;
        ; Otherwise check if at head 1 or 2 and update sector id marks
        ;
        MOV         A,B
        CPI         1
        JZ          write_at_h1
        MVI         C,0
        JMP         head_to_write_ready

write_at_h1:
        MVI         C,1
head_to_write_ready:
        CALL        update_track_head_nrs
        ;
        ; Clear previous status and low-level write track data to disk
        ;
write_track_data:
        LXI         H,format_track_dcb
        LXI         D,read_track_dcb
        CALL        clear_dual_dcb_status
        XRA         A
        STA         recovery_error_flag
        LXI         H,format_track_dcb
        CALL        DSKOPW
        JNC         read_back_written_track
        CC          report_disk_operation_error
        JC          track_write_done
        JMP         write_track_data

        ;
        ; Read back the entire track which was just written
        ;
read_back_written_track:
        LXI         H,read_track_dcb
        CALL        DSKOPW
        CC          recover_disk_drive
        JC          track_write_done
        ;
        ; Check if head 0 was just written, and 1 needs to be written as well
        ;
        MOV         A,B
        ANI         2
        JZ          track_write_done
        DCR         A
        MOV         B,A
        ;
        ; If so, apply head 1 bit in Disk Control Blocks
        ;
        LXI         D,format_track_dcb + DCB_DRVPAR
        LDAX        D
        ORI         008H
        STAX        D
        LXI         D,read_track_dcb + DCB_DRVPAR
        LDAX        D
        ORI         008H
        STAX        D
        ;
        ; Make sure to keep the parity check bytes up to date
        ;
        LXI         D,format_track_dcb + DCB_PARITY
        LDAX        D
        XRI         008H
        STAX        D
        LXI         D,read_track_dcb + DCB_PARITY
        LDAX        D
        XRI         008H
        STAX        D
        ;
        ; Go on to write head 1
        ;
        JMP         write_next_head

track_write_done:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         D
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Try to recover the disk drive after a failed readback
        ;
recover_disk_drive:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        D
        PUSH        H
        ;
        ; Report error that happened based on drive status
        ;
        CALL        report_disk_operation_error
        JC          recover_drive_done
        ;
        ; Update seek Disk Control Blocks with the current drive parameter byte
        ;
        LXI         H,read_track_dcb + DCB_DRVPAR
        MOV         A,M
        LXI         H,seek_relative_down_dcb + DCB_DRVPAR
        MOV         M,A
        LXI         H,seek_relative_up_dcb + DCB_DRVPAR
        MOV         M,A
        ;
        ; Calculate new parity bytes for the seek Disk Control Blocks
        ;
        LXI         H,seek_relative_down_dcb + DCB_COMMAND
        MOV         C,M
        XRA         C
        MOV         B,A
        INX         H
        MOV         C,M
        XRA         C
        LXI         H,seek_relative_down_dcb + DCB_PARITY
        MOV         M,A
        MOV         A,B
        LXI         H,seek_relative_up_dcb + DCB_TRKPAR
        MOV         C,M
        XRA         C
        LXI         H,seek_relative_up_dcb + DCB_PARITY
        MOV         M,A
        ;
        ; Arm seek Disk Control Blocks for operation
        ;
        LXI         H,seek_relative_down_dcb
        LXI         D,seek_relative_up_dcb
        CALL        clear_dual_dcb_status


;//////////////////////////////////////

        ;
        ; Check if track is in the first or second half of the disk
        ;
        LDA         track_nr
        SUI         38
        PUSH        PSW
        ;
        ; If in the second half, step down first, otherwise step up first
        ;
        JM          seek_upwards
seek_downwards:
        ;
        ; Step downards a few tracks
        ;
        LXI         H,seek_relative_down_dcb
        CALL        DSKOPW
        JNC         seek_down_done
        ;
        ; Seek down failed, report error
        ;
        PUSH        PSW
        MVI         A,'c'
        STA         recovery_error_flag
        POP         PSW
        CALL        report_disk_operation_error
        JMP         recover_drive_finished

seek_down_done:
        ;
        ; Check if head has returned to original track after seeking down
        ;
        POP         PSW
        PUSH        PSW
        JM          retry_write_track_data
seek_upwards:
        ;
        ; Step upwards a few tracks
        ;
        LXI         H,seek_relative_up_dcb
        CALL        DSKOPW
        JNC         seek_up_done
        ;
        ; Seek up failed, report error
        ;
        PUSH        PSW
        MVI         A,'c'
        STA         recovery_error_flag
        POP         PSW
        CALL        report_disk_operation_error
        JMP         recover_drive_finished

seek_up_done:
        ;
        ; Check if head has returned to original track after seeking up
        ;
        POP         PSW
        PUSH        PSW
        JM          seek_downwards


;//////////////////////////////////////

        ;
        ; Clear previous status and low-level write track data to disk
        ;
retry_write_track_data:
        LXI         H,format_track_dcb
        LXI         D,read_track_dcb
        CALL        clear_dual_dcb_status
        LXI         H,format_track_dcb
        CALL        DSKOPW
        JNC         retry_read_back_written_track
        CC          report_disk_operation_error
        JC          recover_drive_finished
        JMP         retry_write_track_data

        ;
        ; Read back the entire track which was just written
        ;
retry_read_back_written_track:
        LXI         H,read_track_dcb
        CALL        DSKOPW
        JNC         recover_drive_finished
        ;
        ; Read back failed, report error and give up on disk
        ;
        PUSH        PSW
        MVI         A,'c'
        STA         recovery_error_flag
        POP         PSW
        CALL        report_disk_operation_error
        LXI         D,disk_rejected_str
        LHLD        CO_FCB
        CALL        PUT


;//////////////////////////////////////

        ;
        ; Attempt at retry done
        ;
recover_drive_finished:
        POP         H
recover_drive_done:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         D
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

report_disk_operation_error:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        D
        PUSH        H
        PUSH        PSW
        ;
        ; Get status byte from disk operation, use it as index in pointer list
        ;
        LXI         D,000H
        MOV         A,M
        RAL
        MOV         E,A
        LXI         H,err_msg_ptr_list
        DAD         D
        ;
        ; Get pointer to a particular relevant error message for status
        ;
        MOV         D,M
        INX         H
        MOV         E,M
        ;
        ; Check if pointer to error-message is a null-pointer
        ;
        MOV         B,A
        MOV         A,E
        ORA         A
        JZ          error_not_in_list
        POP         H
        MOV         A,B
        ;
        ; Only print error if status < 00EH, or if error during drive recovery
        ;
        CPI         00EH
        JC          LAB_ram_456d
        CNC         check_if_recovery_error
        JNC         error_reporting_done
LAB_ram_456d:
        CC          print_str
        STC
        JMP         error_reporting_done


;//////////////////////////////////////

error_not_in_list:
        ;
        ; Skip if no actual error, or error not during drive recovery
        ;
        POP         PSW
        ORA         A
        JZ          error_reporting_done
        CALL        check_if_recovery_error
        JNC         error_reporting_done
        ;
        ; Print special message for checksum error...
        ;
        CPI         ERROR_26
        JNZ         print_xmon_error
        LXI         D,checksum_err_str
        CALL        print_str
        STC
        JMP         error_reporting_done

print_xmon_error:
        ;
        ; ... otherwise print standard XMON error
        ;
        ORA         A
        CALL        ERR
        LXI         D,newline_str
        CALL        print_str
        STC
error_reporting_done:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         D
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Returns the Carry-flag if recovery from error flag is set
        ;
check_if_recovery_error:
        PUSH        B
        MOV         C,A
        LDA         recovery_error_flag
        INR         A
        CPI         00CH
        CMC
        MOV         A,C
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Clear status- and error byte of Disk Control Blocks at HL and DE
        ;
clear_dual_dcb_status:
        SUB         A
        MOV         M,A
        INX         H
        MOV         M,A
        STAX        D
        INX         D
        STAX        D
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Get next sector number according to selected interleave list
        ;
get_next_sector_number:
        PUSH        H
        LHLD        interleave_list_ptr
        MOV         A,M
        STA         sector_number
        INX         H
        SHLD        interleave_list_ptr
        POP         H
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Unpack RLE-coded pattern data pointed to by HL into buffer at DE
        ;
unpack_pattern_to_buffer:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        H
        ;
        ; Get pattern segment count
        ;
        MOV         C,M
        ;
        ; Unpack the next segment pattern
        ;
unpack_pattern_segment:
        ;
        ; Get byte count and pattern byte, and check for zero-length
        ;
        INX         H
        MOV         A,M
        INX         H
        MOV         B,M
        ANA         A
        JZ          pattern_segment_ready
        ;
        ; Append given number of pattern-bytes to data
        ;
        XCHG
add_pattern_segment:
        MOV         M,B
        INX         H
        DCR         A
        JNZ         add_pattern_segment
        XCHG
        ;
        ; Check if at end of pattern data
        ;
pattern_segment_ready:
        DCR         C
        JZ          pattern_unpacked
        JMP         unpack_pattern_segment

pattern_unpacked:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Convert ASCII character in A into uppercase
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
        ; Update sector numbers in track data, DE bytes pattern per data field
        ;
update_sector_id_marks:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        D
        PUSH        H
        ;
        ; Determine pattern-length per sector, inclusive id and data fields
        ;
        LXI         H,44
        DAD         D
        ;
        ; Point to sector byte of first sector id field
        ;
        LXI         D,track_pattern_buffer + 146 + 18
        XCHG
        ;
        ; Update sector numbers in id fields according to interleave order
        ;
        INR         B
update_next_sector_nr:
        DCR         B
        JZ          sector_nrs_ready
        CALL        get_next_sector_number
        MOV         M,A
        DAD         D
        JMP         update_next_sector_nr

sector_nrs_ready:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         D
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Update the track nr and head nr in MFM track data. Head nr in C
        ;
update_track_head_nrs:
        ;
        ; Save registers
        ;
        PUSH        B
        PUSH        D
        PUSH        H
        ;
        ; Ready track number and point to track byte of first sector id field
        ;
        LDA         track_nr
        MOV         B,A
        LXI         H,track_pattern_buffer + 146 + 16
        ;
        ; Determine pattern-length per sector and number of sectors
        ;
        LDA         sector_size
        CPI         1
        JZ          update_small_sectors
        LXI         D,44 + 1158 - 1
        MVI         A,8
        JMP         ready_to_update_sectors

update_small_sectors:
        LXI         D,44 + 328 - 1
        MVI         A,26
ready_to_update_sectors:
        ;
        ; Update track and head nr in all sector id fields
        ;
        INR         A
update_next_sector_trackdata:
        DCR         A
        JZ          track_head_nrs_ready
        MOV         M,B
        INX         H
        MOV         M,C
        DAD         D
        JMP         update_next_sector_trackdata

track_head_nrs_ready:
        ;
        ; Recover registers and return
        ;
        POP         H
        POP         D
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print string pointed to by DE
        ;
print_str:
        LDAX        D
        CPI         CR
        JZ          print_str_newline
        CPI         ETX
        RZ
print_next_char:
        CALL        TTO
        INX         D
        JMP         print_str


;//////////////////////////////////////

        ;
        ; Handle new-line cases
        ;
print_str_newline:
        CALL        TTO
        ;
        ; Check autoscroll flag for line number if no autoscroll
        ;
        LDA         ROLLSW
        ORA         A
        JZ          print_str_has_autoscroll
        ;
        ; Manually scroll if cursor is at the very last line
        ;
        CPI         'Y'
        JC          print_str_no_need_to_scroll
        MVI         A,ROLUP
        JMP         print_next_char

print_str_no_need_to_scroll:
        ;
        ; Update autoscroll flag line number
        ;
        INR         A
        STA         ROLLSW
print_str_has_autoscroll:
        ;
        ; Move cursor to next line
        ;
        MVI         A,LF
        JMP         print_next_char


;//////////////////////////////////////////////////////////////////////////////

;
; Multiply binary value in B by 10 into A, and add BCD digit from C
;
add_next_bcd_digit:
        PUSH        B
        MOV         A,B
        RAL
        MOV         B,A
        RAL
        RAL
        ADD         B
        ADD         C
        POP         B
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Convert A to EBCDIC digits in BC
        ;
bcd_byte_to_ebcdic:
        PUSH        PSW
        ANI         0F0H
        RAR
        RAR
        RAR
        RAR
        CALL        bcd_digit_to_ebcdic
        MOV         B,A
        POP         PSW
        ANI         00FH
        CALL        bcd_digit_to_ebcdic
        MOV         C,A
        RET


;//////////////////////////////////////////////////////////////////////////////

;
; Convert 4-bit digit in A from binary to EBCDIC
;
bcd_digit_to_ebcdic:
        CPI         10
        JNC         bcd_is_hex
        ADI         EBCDIC_0
        RET

bcd_is_hex:
        ADI         EBCDIC_A - 10
        RET


;//////////////////////////////////////////////////////////////////////////////

;
; Multiply A with 26 to get index to start of selected interleave list
;
j_get_index_to_interleave_list:
        PUSH        H
        LXI         D,0
        LXI         H,000H
        RAL
        MOV         L,A
        RAL
        RAL
        MOV         E,A
        DAD         D
        DAD         D
        DAD         D
        XCHG
        POP         H
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings and data
;//
;//////////////////////////////////////////////////////////////////////////////

format_track_dcb:
        DB          000H
        DB          000H
        DB          000H
        DB          DCB_CMD_TRK + DCB_CT_WRTE
        DB          000H
        DB          000H
        DB          000H
        DW          track_pattern_buffer
        DB          000H
        DB          000H
        DB          000H

read_track_dcb:
        DB          000H
        DB          000H
        DB          000H
        DB          DCB_CMD_TRK + DCB_CT_READ
        DB          000H
        DB          000H
        DB          000H
        DW          verification_buffer
        DB          000H
        DB          000H
        DB          000H

seek_relative_down_dcb:
        DB          00h
        DB          00h
        DB          00h
        DB          DCB_CMD_TRK + DCB_CT_STEP
        DB          8 + DCB_SDIR_DN
        DB          000H
        DB          000H
        DW          00000H
        DB          000H
        DB          000H
        DB          000H

seek_relative_up_dcb:
        DB          000H
        DB          000H
        DB          000H
        DB          DCB_CMD_TRK + DCB_CT_STEP
        DB          8 + DCB_SDIR_UP
        DB          000H
        DB          000H
        DW          00000H
        DB          000H
        DB          000H
        DB          000H


;//////////////////////////////////////////////////////////////////////////////

first_track_pattern_set:
        DW          fm_blank_sector_pattern
        DW          fm_blank_sector_pattern
        DW          fm_blank_sector_pattern
        DW          fm_blank_sector_pattern
        DW          fm_ermap_sector_pattern
        DW          fm_blank_sector_pattern
        DW          fm_label_record_pattern
        DW          j_fm_dumy_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern
        DW          j_deleted_file_record_pattern


;//////////////////////////////////////

fm_blank_sector_pattern:                            ; 164 BYTES TOTAL
        DB          6
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           1*COUNT + 0FBH       *PATTERN  ;   6 Data-mark
        DW          80*COUNT + EBCDIC_SPCE*PATTERN  ;   7 Data
        DW          48*COUNT + EBCDIC_NULL*PATTERN
        DW           2*COUNT + 099H       *PATTERN  ; 135 CRC
        DW          27*COUNT + 0FFH       *PATTERN  ; 137 Gap3

fm_ermap_sector_pattern:                            ; 164 BYTES TOTAL
        DB          10
        DW            6*COUNT + 000H       *PATTERN ;   0 Preamble
        DW            1*COUNT + 0FBH       *PATTERN ;   6 Data-mark
        DW            1*COUNT + EBCDIC_E   *PATTERN ;   7 Data
        DW            1*COUNT + EBCDIC_R   *PATTERN
        DW            1*COUNT + EBCDIC_M   *PATTERN
        DW            1*COUNT + EBCDIC_A   *PATTERN
        DW            1*COUNT + EBCDIC_P   *PATTERN
        DW          123*COUNT + EBCDIC_SPCE*PATTERN
        DW            2*COUNT + 099H       *PATTERN ; 135 CRC
        DW           27*COUNT + 0FFH       *PATTERN ; 137 Gap3

fm_label_record_pattern:                            ; 164 BYTES TOTAL
        DB          23
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           1*COUNT + 0FBH       *PATTERN  ;   6 Data-mark
        DW           1*COUNT + EBCDIC_V   *PATTERN  ;   7 Data
        DW           1*COUNT + EBCDIC_O   *PATTERN
        DW           1*COUNT + EBCDIC_L   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_I   *PATTERN
        DW           1*COUNT + EBCDIC_B   *PATTERN
        DW           1*COUNT + EBCDIC_M   *PATTERN
        DW           1*COUNT + EBCDIC_I   *PATTERN
        DW           1*COUNT + EBCDIC_R   *PATTERN
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW          61*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_M   *PATTERN
        DW           3*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_W   *PATTERN
        DW          48*COUNT + EBCDIC_SPCE*PATTERN
        DW           2*COUNT + 099H       *PATTERN  ; 135 CRC
        DW          27*COUNT + 0FFH       *PATTERN  ; 137 Gap3

j_fm_dumy_file_record_pattern:                      ; 164 BYTES TOTAL
        DB          35
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           1*COUNT + 0FBH       *PATTERN  ;   6 Data-mark
        DW           1*COUNT + EBCDIC_H   *PATTERN  ;   7 Data
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_R   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_T   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW          15*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           1*COUNT + EBCDIC_6   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           2*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_6   *PATTERN
        DW           4*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_H   *PATTERN
        DW          30*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW          49*COUNT + EBCDIC_SPCE*PATTERN
        DW          02*COUNT + 099H       *PATTERN  ; 135 CRC
        DW          27*COUNT + 0FFH       *PATTERN  ; 137 Gap3

k_fm_dumy_file_record_pattern:                      ; 164 BYTES TOTAL
        DB          37
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           1*COUNT + 0FBH       *PATTERN  ;   6 Data-mark
        DW           1*COUNT + EBCDIC_H   *PATTERN  ;   7 Data
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_R   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_T   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW          14*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_3   *PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_8   *PATTERN
        DW           4*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_E   *PATTERN
        DW          30*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW          49*COUNT + EBCDIC_SPCE*PATTERN
        DW           2*COUNT + 099H       *PATTERN  ; 135 CRC
        DW          27*COUNT + 0FFH       *PATTERN  ; 137 Gap3


j_deleted_file_record_pattern:                      ; 135 BYTES TOTAL
        DB          35
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           0*COUNT + 0A1H       *PATTERN  ;   6 Marker
        DW           1*COUNT + 0F8H       *PATTERN  ;   6 Deleted-mark
        DW           2*COUNT + EBCDIC_D   *PATTERN  ;   7 Data
        DW           1*COUNT + EBCDIC_R   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_T   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_NULL*PATTERN
        DW           1*COUNT + EBCDIC_NULL*PATTERN
        DW          13*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           1*COUNT + EBCDIC_6   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           2*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_6   *PATTERN
        DW           4*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_H   *PATTERN
        DW          30*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW          49*COUNT + EBCDIC_SPCE*PATTERN

k_deleted_file_record_pattern:                      ; 135 BYTES TOTAL
        DB          37
        DW           6*COUNT + 000H       *PATTERN  ;   0 Preamble
        DW           0*COUNT + 0A1H       *PATTERN  ;   6 Marker
        DW           1*COUNT + 0F8H       *PATTERN  ;   6 Deleted-mark
        DW           2*COUNT + EBCDIC_D   *PATTERN  ;   7 Data
        DW           1*COUNT + EBCDIC_R   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_D   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_T   *PATTERN
        DW           1*COUNT + EBCDIC_A   *PATTERN
        DW           1*COUNT + EBCDIC_NULL*PATTERN
        DW           1*COUNT + EBCDIC_NULL*PATTERN
        DW          12*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_2   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_3   *PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_4   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW           1*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_8   *PATTERN
        DW           4*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_E   *PATTERN
        DW          30*COUNT + EBCDIC_SPCE*PATTERN
        DW           1*COUNT + EBCDIC_7   *PATTERN
        DW           1*COUNT + EBCDIC_5   *PATTERN
        DW           2*COUNT + EBCDIC_0   *PATTERN
        DW           1*COUNT + EBCDIC_1   *PATTERN
        DW          49*COUNT + EBCDIC_SPCE*PATTERN

deleted_file_end_pattern:                           ;  29/56 BYTES (FM/MFM)
        DB          2
        DW            2*COUNT + 099H*PATTERN        ;   0/ 0 CRC
        DW           27*COUNT + 0FFH*PATTERN        ;   2/ 2 Gap3

mfm_empty_sector_pattern:                           ; 328/1158 BYTES (Type J/K)
        DB          10
        DW          12*COUNT + 000H       *PATTERN  ;   0/   0 Preamble
        DW           3*COUNT + 0A1H       *PATTERN  ;  12/  12 Marker
        DW           1*COUNT + 0FBH       *PATTERN  ;  15/  15 Data-mark
        DW          63*COUNT + EBCDIC_SPCE*PATTERN  ;  16/  16 Data
        DW          63*COUNT + EBCDIC_SPCE*PATTERN
        DW          63*COUNT + EBCDIC_SPCE*PATTERN
        DW          63*COUNT + EBCDIC_SPCE*PATTERN
        DW           4*COUNT + EBCDIC_SPCE*PATTERN
        DW           2*COUNT + 099H       *PATTERN  ; 272/1040 CRC
        DW          54*COUNT + 04EH       *PATTERN  ; 274/1042 Gap3

sector_header_pattern:                              ;  24/44 BYTES (FM/MFM)
        DB          9
        DW           6*COUNT + 000H*PATTERN         ;   0/ 0 Preamble
        DW           0*COUNT + 0A1H*PATTERN         ;   6/12 Marker
        DW           1*COUNT + 0FEH*PATTERN         ;   6/15 ID-mark
        DW           1*COUNT + 000H*PATTERN         ;   7/16 Track number
        DW           1*COUNT + 000H*PATTERN         ;   8/17 Head number
        DW           1*COUNT + 000H*PATTERN         ;   9/18 Sector number
        DW           1*COUNT + 000H*PATTERN         ;  10/19 Sector length
        DW           2*COUNT + 099H*PATTERN         ;  11/20 CRC
        DW          11*COUNT + 0FFH*PATTERN         ;  13/22 Gap2

fm_track_end_padding_pattern:                       ; 247 BYTES TOTAL
        DB          1
        DW          247*COUNT + 0FFH*PATTERN        ;   0 Gap4

mfm_track_end_padding_pattern:                      ; 598/654 BYTES (Type J/K)
        DB          3
        DW          255*COUNT + 04EH*PATTERN        ;   0/  0 Gap4
        DW          255*COUNT + 04EH*PATTERN
        DW           88*COUNT + 04EH*PATTERN

fm_track_header_pattern:                            ;  73 BYTES TOTAL
        DB          4
        DW          40*COUNT + 0FFH*PATTERN         ;   0 Gap
        DW           6*COUNT + 000H*PATTERN         ;  40 Preamble
        DW           1*COUNT + 0FCH*PATTERN         ;  46 Index-mark
        DW          26*COUNT + 0FFH*PATTERN         ;  47 Gap1

mfm_track_header_pattern:                           ; 146 BYTES TOTAL
        DB          5
        DW          80*COUNT + 04EH*PATTERN         ;   0 Gap
        DW          12*COUNT + 000H*PATTERN         ;  80 Preamble
        DW           3*COUNT + 0C2H*PATTERN         ;  92 Marker
        DW           1*COUNT + 0FCH*PATTERN         ;  95 Index-mark
        DW          50*COUNT + 04EH*PATTERN         ;  96 Gap1


;//////////////////////////////////////

j_interleave_lists:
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

k_interleave_lists:
        DB          1,2,3,4,5,6,7,8
        DB          1,5,2,6,3,7,4,8
        DB          1,4,7,2,5,8,3,6
        DB          1,3,5,7,2,4,6,8
        DB          1,6,3,8,5,2,7,4
        DB          1,5,4,8,3,7,2,6
        DB          1,8,7,6,5,4,3,2


;//////////////////////////////////////////////////////////////////////////////

err_msg_ptr_list:
        DW          00000H
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_disk_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_track_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          invalid_sector_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          drive_not_ready_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          block_size_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          density_err_str
        DW          00000H
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str
        DW          panic_err_str


;//////////////////////////////////////

track_nr:
        DB          000H
sector_number:
        DB          000H
drive_number:
        DB          -1
sector_size:
        DB          -1
        DB          000H
        DB          000H
data_mark_pattern_list_ptr:
current_sector_pattern_ptr:
        DW          00000H
ibm_physical_rec_sequence:
        DB          1
interleave_factor:
interleave_list_start_ptr:
        DW          1
interleave_list_ptr:
        DW          00000H
recovery_error_flag:
        DB          000H


;//////////////////////////////////////////////////////////////////////////////

track_pattern_buffer:
        DB          000H
        DB          0FFH
        DS          146 + 26*(44+328) + 2222 - 2

verification_buffer:
        DS          146 + 26*(44+328) + 2222 - 15
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH


;//////////////////////////////////////////////////////////////////////////////

invalid_sector_sequence_str:
        DB          'SECTOR SEQUENCE PARAMETER NOT IN RANGE 1-25 (256-2D) OR 1-7 (1024-2D)',CR,ETX
invalid_drive_str:
        DB          'IMPROPER UNIT SPECIFICATION',BEL,CR,ETX
operation_aborted_str:
        DB          'OPERATION ABORTED',BEL,CR,ETX
newline_str:
        DB          CR,ETX
welcome_prompt_str:
        DB          'INITIALIZATION OF 256 BYTES/SECTOR DISKETTE ON DRIVE 0 REQUIRED (Y/N) ?',CR
operation_interrupted_str:
        DB          'OPERATION INTERRUPTED',BEL,CR,ETX
operation_completed_str:
        DB          'OPERATION COMPLETED',BEL,CR,ETX
disk_rejected_str:
        DB          'SUGGEST DISKETTE IS REJECTED',CR,ETX
more_disks_prompt_str:
        DB          'DO YOU WISH TO INITIALISE ANY MORE DISKETTES (Y/N) ?',CR


;//////////////////////////////////////

        DB          'BAD LUCK',CR,ETX
        DB          'SECTOR MISSING',CR,ETX
        DB          'CRC MISSING',CR,ETX
        DB          'TIMING ERROR DURING READ/WRITE DATA TRANSFER',CR,ETX
        DB          'NO ADDRESS MARK',CR,ETX
        DB          'DELETED DATA RECORD',CR,ETX
        DB          'TIMING ERROR IN READ OPERATION',CR,ETX
block_size_err_str:
        DB          'BLOCK SIZE ERROR',CR,ETX
drive_not_ready_err_str:
        DB          'DRIVE NOT READY',CR,ETX
checksum_err_str:
        DB          'CHECKSUM ERROR',CR,ETX
invalid_disk_err_str:
        DB          'NON-VALID DISKETTE COMMAND',CR,ETX
invalid_track_err_str:
        DB          'TRACK NO. > 76',CR,ETX
invalid_sector_err_str:
        DB          'SECTOR NO. =0 OR >26',CR,ETX
panic_err_str:
        DB          'PANIC !!!',CR,ETX
density_err_str:
        DB          'DENSITY ERROR',CR,ETX


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Paches
;//
;//////////////////////////////////////////////////////////////////////////////

        DB          0C4H
        DB          0CDH,0D6H


;//////////////////////////////////////////////////////////////////////////////

reset_interleave_iterator:
        MVI         A,1
        STA         sector_number
        LHLD        interleave_list_start_ptr
        RET


;//////////////////////////////////////////////////////////////////////////////

        DB          0CDH,0E3H,0C6H
        DB          03AH,038H,0C1H
        DB          0CDH,070H

        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH,0FFH
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          000H,000H,000H,000H,000H,000H,000H,000H
        DB          0FFH
