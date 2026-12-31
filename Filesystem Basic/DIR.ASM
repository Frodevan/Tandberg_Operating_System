;//////////////////////////////////////////////////////////////////////////////
;//
;//     DIR - Directory listing
;//
;//         Extra parameters:
;//
;//             [$[I[,]][:<Tn>:[,I]]]
;//
;//                 I           Show invisible files (for drive type F and D)
;//                 Tn          Drive type and number, default :D0:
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
;//         Outputs a directory listing of all files on the specified drive. Output
;//         will primarely be sent to SO, but CO will be used if no SO is assigned.
;//         The columns in the prinout will depend on the drive type used.
;//
;//         When using CO as default output, the file-listing is printed in pages.
;//         To go to the next page, press any key on the keyboard except Q. In the
;//         case Q is pressed, the directory listing will end immediately. It
;//         should be noted that if SO=:CO: is assigned, the listing will on the
;//         contrary not have any pagebreaks.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0xC25E
;//
;//                 -> First version I have
;//                 -> Has a bug where aliases claim to have a file size
;//                 -> Has a bug where the name-extension deliminer is printed
;//                    even if the file/label has no extension. Affects filenames
;//                    of intel files, as well as both intel and tape labels.
;//                 -> Has a bug where all files on tape are listed, even hidden
;//                    files, regardless of the I command line argument being used
;//                 -> Has a bug where the tape-file attributes are printed off-
;//                    by-one character to the left
;//                 -> Has a bug where an additional / is printed on the summary-
;//                    line for each tape track
;//                 -> Has a bug where the datapointer is not set correctly when
;//                    printing the tape-track summary for track 2 to 4
;//                 -> Has a bug where the file size of an empty intel-file will
;//                    print as attribute-character 083H and the number 88480
;//                 -> Has a bug where an empty file will claim to use 65439 blocks
;//
;//             1.5a: Entry at 0xC000
;//
;//                 -> Flushes excess console input before ending
;//                 -> Small optimalizations, like when checking drive number
;//                 -> Pads out layout with additional cartridge returns
;//                 -> Prints track number on tape summary
;//                 -> Waits until first IBM file found before printing header
;//                 -> Asserts valid IBM file-entry tags
;//                 -> Key to prematurely end listing changed from E to Q
;//                 -> Fixes the file-extension bug from v1.2 for intel files and
;//                    tape labels
;//                 -> Fixes the alias bug from v1.2
;//                 -> Fixes the tape-attribute print position from v1.2
;//                 -> Fixes the two tape-track summary print issues from v1.2
;//                 -> Fixes tape-track 2-4 summary bug from v1.2
;//                 -> Fixes file-size bug of empty intel-files
;//
;//             1.5b: Entry at 0xC293
;//
;//                 -> Recognizes B and J as valid drive types
;//
;//             1.6a: Entry at 0xC165
;//
;//                 -> Reverts the changes from v1.5b
;//                 -> Version ID written to 0x2700
;//                 -> Ends file listing for drive type F at first case of an entry
;//                    which has never been used, instead of scanning entire file
;//                    directory
;//                 -> Adds printing of the X attribute to drive type F and M
;//
;//             1.6b: Entry at 0xC165
;//
;//                 -> Reintroduces support for B and J drive types
;//                 -> Fixes the intel-file block-counting bug from v1.2
;//                 -> Fixes the drive type bug introduced in v1.5b
;//
;//             2.0a: Entry at 0x2A0A
;//
;//                 -> Removes support for tape drive
;//                 -> Adds support for double-sided drive types, allthough double-
;//                    sided IBM format is recognized but not implemented
;//                 -> Changes default drive to :D0:
;//                 -> No longer skips block-count for alias files
;//                 -> More flexible command line option placement
;//                 -> Removes whitespaces in label printout
;//                 -> Adds a bug where attributes B, J and R won't be printed
;//                    for double-sided disks
;//
;//             2.0b: Entry at 0x2A0A
;//
;//                 -> Adds routine for IBM double-sided drive type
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
TRUE        EQU     -1          ; Boolean True

;
; ASCII control characters
;
NULL        EQU     000H        ; Null character
LF          EQU     00AH        ; Line Feed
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
TTI         EQU     00040H      ; Console input
TTO         EQU     00043H      ; Console output
DCALW       EQU     00070H      ; Reset disk drive with wait
DSRDW       EQU     00073H      ; Read from disk with wait
DSRAW       EQU     0007CH      ; Read from disk with wait and translate EBCDIC to ASCII
LOCDIR      EQU     00085H      ; Look up filetable entry of filename on disk
DDSRDW      EQU     00097H      ; Read from double-sided disk with wait
DDSRAW      EQU     000A0H      ; Read from double-sided disk with wait and translate EBCDIC to ASCII

;
; XMON and TOS system data
;
SIGNATURE   EQU     02700H      ; Program signature
MAP1        EQU     02739H      ; Block address of first half of mapfile data
MAP2        EQU     0273BH      ; Block address of last half of mapfile data

;
; TOS system calls
;
INCHAR      EQU     0FD09H      ; Input single character
OUTCHAR     EQU     0FD0CH      ; Output single character
PUT         EQU     0FD12H      ; Output string of characters, inclusive CR
PUTSTR      EQU     0FD15H      ; Output string of characters, exclusive CR
GETBIN      EQU     0FD18H      ; Input a given number of raw bytes
PUTBIN      EQU     0FD1BH      ; Output a given number of raw bytes
OPEN        EQU     0FD1EH      ; Open block device
NEXTFILE    EQU     0FE27H      ; Get next file on drive

;
; TOS constants
;
TABIN_PTR   EQU     0FDEAH      ; Pointer to Intel floppy disk device driver

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer
SO_FCB      EQU     0FF06H      ; Standard output abstract file FCB pointer

;
; TOS Errors
;
ERROR_20    EQU     020H        ; DELETED DATA RECORD

;
; TOS file attributes
;
ATTR_I      EQU     001H        ; Invisible file
ATTR_S      EQU     002H        ; System file
ATTR_W      EQU     004H        ; Write-protected file
ATTR_A      EQU     008H        ; Alias file
ATTR_B      EQU     010H        ; BASIC program file (EC-10 multiuser BASIC)
ATTR_D      EQU     020H        ; Data file (EC-10 multiuser BASIC)
ATTR_X      EQU     040H        ; Direct-access file
ATTR_F      EQU     080H        ; Format file

;
; TOS-II file attributes byte 1
;
ATTR_Q_DSDD EQU     001H        ; (Unused)
ATTR_S_DSDD EQU     004H        ; System file
ATTR_T_DSDD EQU     008H        ; (Unused)
ATTR_U_DSDD EQU     010H        ; (Unused)
ATTR_V_DSDD EQU     020H        ; (Unused)
ATTR_W_DSDD EQU     040H        ; Write-protected file
ATTR_X_DSDD EQU     080H        ; Direct-access file

;
; TOS-II file attributes byte 2
;
ATTR_I_DSDD EQU     001H        ; Invisible file
ATTR_K_DSDD EQU     004H        ; (Unused)
ATTR_L_DSDD EQU     008H        ; (Unused)
ATTR_M_DSDD EQU     010H        ; (Reserved)
ATTR_N_DSDD EQU     020H        ; New file (not backed up by BACKUP)
ATTR_O_DSDD EQU     040H        ; (Unused)
ATTR_P_DSDD EQU     080H        ; (Unused)

;
; TOS-II file attributes byte 3
;
ATTR_A_DSDD EQU     001H        ; (Unused)
ATTR_C_DSDD EQU     004H        ; (Unused)
ATTR_D_DSDD EQU     008H        ; Direct-data file
ATTR_E_DSDD EQU     010H        ; (Unused)
ATTR_F_DSDD EQU     020H        ; Format file
ATTR_G_DSDD EQU     040H        ; (Unused)
ATTR_H_DSDD EQU     080H        ; (Unused)

;
; TOS File Control Block, block device variables
;
FCB_READ    EQU     008H        ; Device-driver Read API call
FCB_OPEN    EQU     00CH        ; Device-driver Open API call
FCB_CLOSE   EQU     00EH        ; Device-driver Close API call
FCB_DRVNR   EQU     011H        ; Drive number

;
; FCB mode flags
;
FM_INPUT    EQU     001H        ; File open for reading flag
FM_BINARY   EQU     004H        ; Binary flag


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'DIR',NULL,NULL,NULL
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Data
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
sp_backup:
        DW          2
input_char:
        DB          NULL
option_i_flag:
        DB          FALSE
current_drive_type:
        DB          'D'
use_console_flag:
        DB          FALSE
SO_FCB_backup:
        DW          00000H
total_block_count:
        DW          00000H

input_data_buffer:
        DS          256
dir_file_linking_block_buffer:
        DS          256


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Initialization
;//
;//////////////////////////////////////////////////////////////////////////////

start:
        ;
        ; Save stack pointer for easy breaking out of program from subroutines
        ;
        LXI         H,00000H
        DAD         SP
        SHLD        sp_backup
        ;
        ; Prioritize standard output file over console output, if assigned
        ;
        LHLD        SO_FCB
        SHLD        SO_FCB_backup
        MOV         A,H
        ORA         L
        JNZ         output_file_set
        LHLD        CO_FCB
        SHLD        SO_FCB
        MVI         A,TRUE
        STA         use_console_flag
output_file_set:
        ;
        ; Set default drive number and switches
        ;
        SUB         A
        STA         directory_file_fcb + FCB_DRVNR
        STA         option_i_flag
        ;
        ; Check if CLI input is a buffered line-based file
        ;
        LHLD        CI_FCB
        MOV         A,M
        CPI         4
        JNZ         parse_args
        ;
        ; Verify that there are CLI data pending in file
        ;
        INX         H
        INX         H
        MOV         E,M             ; CI_FCB + FCB_BUFIDX
        INX         H
        MOV         D,M
        PUSH        D
        INX         H
        INX         H
        INX         H
        MOV         E,M             ; CI_FCB + FCB_BUFPTR
        INX         H
        MOV         D,M
        POP         H
        DAD         D
        MOV         A,M
        CPI         LF
        JZ          use_tos_dsdd_format

;//////////////////////////////////////

        ;
        ; Parse input arguments
        ;
parse_args:
        ;
        ; Parse for command line switches
        ;
        CALL        get_next_char
        CPI         CR
        JZ          use_tos_dsdd_format
        CALL        to_uppercase
        CPI         'I'
        JNZ         cli_switches_set
        MVI         A,TRUE
        STA         option_i_flag
        CALL        get_next_char
        CPI         CR
        JZ          use_tos_dsdd_format
        CPI         ','
        JNZ         cli_switches_set
        CALL        get_next_char
cli_switches_set:
        ;
        ; Parse for drive designator
        ;
        CPI         ':'
        JNZ         invalid_drive
        CALL        get_next_char
        CALL        to_uppercase
        STA         current_drive_type
        CALL        get_next_char
        SUI         '0'
        JM          invalid_drive
        CPI         4
        JP          invalid_drive
        STA         directory_file_fcb + FCB_DRVNR
        CALL        get_next_char
        CPI         ':'
        JNZ         invalid_drive
        CALL        get_next_char
        CPI         CR
        JZ          drive_set
        CPI         ','
        JNZ         invalid_drive
        ;
        ; Parse for command line switches, again
        ;
        CALL        get_next_char
        CALL        to_uppercase
        CPI         'I'
        JNZ         invalid_drive
        MVI         A,TRUE
        STA         option_i_flag
        CALL        get_next_char
        CPI         CR
        JNZ         invalid_drive
drive_set:
        ;
        ; Check and verify drive type
        ;
        LDA         current_drive_type
        CPI         'D'
        JZ          use_tos_dsdd_format
        CPI         'F'
        JZ          use_tos_sssd_format
        CPI         'I'
        JZ          use_ibm_dsdd_format
        CPI         'J'
        JZ          use_ibm_sssd_format
        JMP         invalid_drive


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: List files on single-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

directory_file_fcb:
        DB          5
        DB          FM_BINARY
        DW          0
        DW          128
        DW          input_data_buffer
        DW          00000H
        DW          00000H
        DW          00000H
        DW          00000H
        DB          0
        DB          0
        DB          'ISIS',NULL,NULL
        DB          'DIR'
        DB          001H
        DW          00000H
        DB          0
        DB          0
        DW          dir_file_linking_block_buffer


;//////////////////////////////////////

intel_file_entry_buffer:
        DS          16

intel_mapfile_name:
        DB          'ISIS',NULL,NULL
        DB          'MAP'


;//////////////////////////////////////

attribute_list:
        DB          ATTR_F,'F'
        DB          ATTR_X,'X'
        DB          ATTR_D,'D'
        DB          ATTR_B,'B'
        DB          ATTR_A,'A'
        DB          ATTR_W,'W'
        DB          ATTR_S,'S'
        DB          ATTR_I,'I'
        DB          NULL


;//////////////////////////////////////////////////////////////////////////////

use_tos_sssd_format:
        ;
        ; Reset disk drive and read disk label
        ;
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DCALW
        JC          exit_program
        LXI         H,input_data_buffer
        LXI         B,26
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DSRDW
        JC          exit_program
        ;
        ; Prepare disk label string
        ;
        LXI         D,dir_label_str + 13
        LXI         H,input_data_buffer
        LXI         B,00603H
        ;
        ; Insert main name of label into string
        ;
intel_labelname_copy_next_char:
        MOV         A,M
        ANA         A
        JZ          intel_main_labelname_ready
        STAX        D
        INX         H
        INX         D
        DCR         B
        JNZ         intel_labelname_copy_next_char
        JMP         intel_copy_labelext

intel_main_labelname_ready:
        ;
        ; Skip whitespace at the end of the main part of the label name
        ;
intel_labelname_skip_whitespace_loop:
        INX         H
        DCR         B
        JNZ         intel_labelname_skip_whitespace_loop
        ;
        ; Insert extension of label into string, if present
        ;
intel_copy_labelext:
        MOV         A,M
        ANA         A
        JZ          intel_label_str_ready
        MVI         A,'.'
        STAX        D
        INX         D
intel_labelext_copy_next_char:
        MOV         A,M
        ANA         A
        JZ          intel_label_str_ready
        STAX        D
        INX         H
        INX         D
        DCR         C
        JNZ         intel_labelext_copy_next_char
intel_label_str_ready:
        MVI         A,CR
        STAX        D
        ;
        ; Print disk label and file listing header
        ;
        LXI         D,dir_label_str
        CALL        print_str
        CALL        print_newline
        LXI         D,tos_dir_header_str
        CALL        print_str
        CALL        print_newline
        ;
        ; Prepare FCB for filetable directory file
        ;
        LHLD        TABIN_PTR
        PUSH        H
        LXI         B,006H
        DAD         B
        SHLD        directory_file_fcb + FCB_READ
        POP         H
        SHLD        directory_file_fcb + FCB_OPEN
        LXI         B,00CH
        DAD         B
        SHLD        directory_file_fcb + FCB_CLOSE
        ;
        ; Open filetable directory file for reading
        ;
        LXI         H,directory_file_fcb
        MVI         A,FM_INPUT
        CALL        OPEN
        JC          exit_program
        ;
        ; List file directory
        ;
list_next_intel_file:
        ;
        ; Copy directory entry
        ;
        LXI         D,intel_file_entry_buffer
        MVI         B,16
        LXI         H,directory_file_fcb
        CALL        GETBIN
        JC          intel_end_of_directory
        ;
        ; Check status of file
        ;
        LDA         intel_file_entry_buffer
        ANA         A
        JZ          check_intel_file
        CPI         07FH
        JZ          intel_end_of_directory
        JMP         list_next_intel_file

check_intel_file:
        ;
        ; Check invisible attribute, if not I switch
        ;
        LDA         option_i_flag
        ORA         A
        JNZ         list_intel_file
        LDA         intel_file_entry_buffer + 00AH
        ANI         ATTR_I
        JNZ         list_next_intel_file


;//////////////////////////////////////

list_intel_file:
        ;
        ; Prepare filename for printing
        ;
        LXI         H,intel_file_entry_buffer + 001H
        MVI         B,9
intel_filename_prepare_next_char:
        MOV         A,M
        ANA         A
        JNZ         intel_filename_char_ready
        MVI         M,' '
intel_filename_char_ready:
        INX         H
        DCR         B
        JNZ         intel_filename_prepare_next_char
        ;
        ; Print filename
        ;
        LXI         D,intel_file_entry_buffer + 001H
        LHLD        SO_FCB
        MVI         B,6
        CALL        PUTBIN
        JC          exit_program
        ;
        ; Print filename extension deliminer, if extension present
        ;
        LDA         intel_file_entry_buffer + 007H
        CPI         ' '
        JZ          intel_file_ext_deliminer_ready
        MVI         A,'.'
intel_file_ext_deliminer_ready:
        CALL        print_char
        ;
        ; Print filename extension deliminer, if extension present
        ;
        LXI         D,intel_file_entry_buffer + 007H
        MVI         B,3
        CALL        PUTBIN
        JC          exit_program
        ;
        ; Count and print blocks used by file
        ;
        LHLD        total_block_count
        XCHG
        LHLD        intel_file_entry_buffer + 00CH
        PUSH        D
        PUSH        H
        LXI         B,1
        MOV         A,L
        ORA         H
        JZ          linking_blocks_counted
        DCX         H
        LXI         D,-62
count_next_linking_block:
        DAD         D
        JNC         linking_blocks_counted
        INX         B
        JMP         count_next_linking_block

linking_blocks_counted:
        POP         H
        DAD         B
        POP         D
        PUSH        H
        DAD         D
        SHLD        total_block_count
        POP         H
        CALL        print_word
        MVI         B,3
        CALL        print_spaces
        ;
        ; Print file size
        ;
        LDA         intel_file_entry_buffer + 00BH
        MOV         E,A
        MVI         D,000H
        LHLD        intel_file_entry_buffer + 00CH
        CALL        calculate_file_size
        CALL        print_big_number
        MVI         A,' '
        CALL        print_char
        ;
        ; Print file attributes
        ;
        LDA         intel_file_entry_buffer + 00AH
        CALL        print_attribute_list
        JMP         list_next_intel_file


;//////////////////////////////////////

print_attribute_list:
        ;
        ; Prepare to print attributes if any is set
        ;
        MOV         B,A
        ANA         A
        JZ          done_printing_attributes
        PUSH        H
        LXI         H,attribute_list
print_next_atribute:
        ;
        ; Get bitmask of attribute
        ;
        MOV         A,M
        ORA         A
        JZ          all_attributes_printed
        ;
        ; Check if attribute bit is set and print its tag if so
        ;
        ANA         B
        INX         H
        MOV         A,M
        INX         H
        CNZ         print_char
        JMP         print_next_atribute

all_attributes_printed:
        POP         H
done_printing_attributes:
        CALL        print_newline
        RET


;//////////////////////////////////////

intel_end_of_directory:
        ;
        ; Print overal block count of files on disk
        ;
        MVI         B,10
        CALL        print_spaces
        LHLD        total_block_count
        CALL        print_word
        CALL        print_newline
        ;
        ; Load disk mapfile
        ;
        LXI         H,intel_mapfile_name
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        LOCDIR
        JC          exit_program
        ;
        ; Count blocks reserved in mapfile
        ;
        LXI         H,0
        SHLD        total_block_count
        LHLD        MAP1
        CALL        add_bits_in_sector
        LHLD        MAP2
        CALL        add_bits_in_sector
        ;
        ; Print number of blocks reserved
        ;
        CALL        print_newline
        LXI         D,map_status_str
        CALL        print_partial_str
        LHLD        total_block_count
        CALL        print_word
        LXI         D,blocks_used_str
        CALL        print_str
        JMP         file_listing_end


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Calculate file size based on HL blocks used and final block size E
        ;
calculate_file_size:
        ;
        ; Check for edge-case where file is completely empty
        ;
        MOV         A,L
        ORA         H
        JZ          block_count_ready
        ;
        ; Subtract 1 from HL since we are adding the last block size separately
        ;
        DCX         H
block_count_ready:
        ;
        ; Multiply full block count with block size of 128
        ;
        XRA         A
        MOV         A,H
        RAR
        STA         big_number
        MOV         A,L
        RAR
        STA         big_number+1
        RAR
        ANI         080H
        ;
        ; Add final block size E to result
        ;
        ADD         E
        STA         big_number+2
        LDA         big_number+1
        ACI         0
        STA         big_number+1
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Count all bits set in sector addressed by HL, and add to total count
        ;
add_bits_in_sector:
        ;
        ; Read sector from disk
        ;
        MOV         B,H
        MOV         C,L
        LXI         H,input_data_buffer
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DSRDW
        JC          exit_program
        ;
        ; Prepare to count bits in all 128 bytes
        ;
        LXI         D,0
        MVI         B,128
count_bits_in_next_byte:
        ;
        ; Set up bitmask to count bits in byte
        ;
        MVI         C,080H
        MOV         A,C
count_next_bit_in_byte:
        ANA         M
        JZ          done_counting_bit
        INX         D
done_counting_bit:
        ;
        ; Advance bitmask to next bit
        ;
        MOV         A,C
        RAR
        MOV         C,A
        JNC         count_next_bit_in_byte
        ;
        ; Advance to next byte of sector
        ;
        INX         H
        DCR         B
        JNZ         count_bits_in_next_byte
        ;
        ; Add bitcount to total count
        ;
        LHLD        total_block_count
        DAD         D
        SHLD        total_block_count
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: List files on double-sided TOS disk
;//
;//////////////////////////////////////////////////////////////////////////////

directory_iterator:
        DB          FALSE
        DB          0
        DW          dir_file_linking_block_buffer
        DW          input_data_buffer
        DW          00000H
        DW          00000H
        DW          0*DISK_TRACK + 0*DISK_SECTOR


;//////////////////////////////////////

file_entry_ptr:
        DW          00000H


;//////////////////////////////////////

attribute_list_byte_1:
        DB          ATTR_X_DSDD,'X'
        DB          ATTR_W_DSDD,'W'
        DB          ATTR_V_DSDD,'V'
        DB          ATTR_U_DSDD,'U'
        DB          ATTR_T_DSDD,'T'
        DB          ATTR_S_DSDD,'S'
        DB          ATTR_T_DSDD,'R'
        DB          ATTR_Q_DSDD,'Q'
        DB          NULL

attribute_list_byte_2:
        DB          ATTR_P_DSDD,'P'
        DB          ATTR_O_DSDD,'O'
        DB          ATTR_N_DSDD,'N'
        DB          ATTR_M_DSDD,'M'
        DB          ATTR_L_DSDD,'L'
        DB          ATTR_K_DSDD,'K'
        DB          ATTR_L_DSDD,'J'
        DB          ATTR_I_DSDD,'I'
        DB          NULL

attribute_list_byte_3:
        DB          ATTR_H_DSDD,'H'
        DB          ATTR_G_DSDD,'G'
        DB          ATTR_F_DSDD,'F'
        DB          ATTR_E_DSDD,'E'
        DB          ATTR_D_DSDD,'D'
        DB          ATTR_C_DSDD,'C'
        DB          ATTR_D_DSDD,'B'
        DB          ATTR_A_DSDD,'A'
        DB          NULL


;//////////////////////////////////////

tos_dsdd_signature:
        DB          'TANDBERG'


;//////////////////////////////////////////////////////////////////////////////

use_tos_dsdd_format:
        ;
        ; Check disk format signature, to verify it's a TOS double-sided disk
        ;
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DCALW
        JC          exit_program
        LXI         H,input_data_buffer
        LXI         B,1*DISK_TRACK + 26*DISK_SECTOR
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DDSRDW
        JC          exit_program
        LXI         H,input_data_buffer + 011H
        LXI         D,tos_dsdd_signature
        MVI         B,8
verify_format_signature_loop:
        LDAX        D
        CMP         M
        JNZ         unrecognized_floppy_format
        INX         H
        INX         D
        DCR         B
        JNZ         verify_format_signature_loop
        ;
        ; Prepare disk label string
        ;
        LXI         D,dir_label_str + 13
        LXI         H,input_data_buffer
        LXI         B,00603H
        ;
        ; Insert main name of label into string
        ;
labelname_copy_next_char:
        MOV         A,M
        ANA         A
        JZ          main_labelname_ready
        STAX        D
        INX         H
        INX         D
        DCR         B
        JNZ         labelname_copy_next_char
main_labelname_ready:
        INR         B
        INR         B
        ;
        ; Skip whitespace at the end of the main part of the label name
        ;
labelname_skip_whitespace_loop:
        INX         H
        DCR         B
        JNZ         labelname_skip_whitespace_loop
        ;
        ; Insert extension of label into string, if present
        ;
        MOV         A,M
        ANA         A
        JZ          label_str_ready
        MVI         A,'.'
        STAX        D
        INX         D
labelext_copy_next_char:
        MOV         A,M
        ANA         A
        JZ          label_str_ready
        STAX        D
        INX         H
        INX         D
        DCR         C
        JNZ         labelext_copy_next_char
label_str_ready:
        MVI         A,CR
        STAX        D
        ;
        ; Print disk label and file listing header
        ;
        LXI         D,dir_label_str
        CALL        print_str
        CALL        print_newline
        LXI         D,tos_dir_header_str
        CALL        print_str
        CALL        print_newline
        ;
        ; Prepare to iterate through double-sided TOS-II disk directory
        ;
        XRA         A
        STA         directory_iterator
        LDA         directory_file_fcb + FCB_DRVNR
        STA         directory_iterator + 001H
list_next_file:
        ;
        ; Get next directory entry via iterator
        ;
        MVI         B,'D'
        LXI         H,directory_iterator
        CALL        NEXTFILE
        JC          abort_listing
        SHLD        file_entry_ptr
        ;
        ; Check status of file
        ;
        MOV         A,M
        ANA         A
        JZ          check_file
        CPI         07FH
        JZ          end_of_directory
        JMP         list_next_file

check_file:
        ;
        ; Check invisible attribute, if not I switch
        ;
        LDA         option_i_flag
        ORA         A
        JNZ         list_file
        LHLD        file_entry_ptr
        LXI         D,00FH
        DAD         D
        MOV         A,M
        ANI         ATTR_I_DSDD
        JNZ         list_next_file


;//////////////////////////////////////

list_file:
        ;
        ; Prepare filename for printing
        ;
        LHLD        file_entry_ptr
        INX         H
        MVI         B,13
filename_prepare_next_char:
        MOV         A,M
        ANA         A
        JNZ         filename_char_ready
        MVI         M,' '
filename_char_ready:
        INX         H
        DCR         B
        JNZ         filename_prepare_next_char
        ;
        ; Print filename
        ;
        LHLD        file_entry_ptr
        INX         H
        XCHG
        LHLD        SO_FCB
        MVI         B,6
        CALL        PUTBIN
        JC          exit_program
        ;
        ; Print filename extension deliminer, if extension present
        ;
        LHLD        file_entry_ptr
        LXI         D,9
        DAD         D
        PUSH        H
        MOV         A,M
        CPI         ' '
        JZ          file_ext_deliminer_ready
        MVI         A,'.'
file_ext_deliminer_ready:
        CALL        print_char
        POP         D
        ;
        ; Print filename extension deliminer, if extension present
        ;
        LHLD        SO_FCB
        MVI         B,3
        CALL        PUTBIN
        JC          exit_program
        LHLD        file_entry_ptr
        ;
        ; Prepare to count blocks and print file-size
        ;
        LXI         D,011H
        DAD         D
        MOV         E,M
        INX         H
        MOV         D,M
        INX         H
        PUSH        D
        MOV         E,M
        INX         H
        MOV         D,M
        PUSH        D
        ;
        ; Count and print blocks used by file
        ;
        LHLD        total_block_count
        XCHG
        PUSH        D
        PUSH        H
        LXI         B,1
        MOV         A,L
        ORA         H
        JZ          d_linking_blocks_counted
        DCX         H
        LXI         D,-62
d_count_next_linking_block:
        DAD         D
        JNC         d_linking_blocks_counted
        INX         B
        JMP         d_count_next_linking_block

d_linking_blocks_counted:
        POP         H
        DAD         B
        POP         D
        PUSH        H
        DAD         D
        SHLD        total_block_count
        POP         H
        CALL        print_word
        MVI         B,3
        CALL        print_spaces
        ;
        ; Print file size
        ;
        POP         H
        POP         D
        CALL        d_calculate_file_size
        CALL        print_big_number
        MVI         A,' '
        CALL        print_char
        ;
        ; Print file attributes
        ;
        LHLD        file_entry_ptr
        LXI         D,00EH
        DAD         D
        MOV         A,M
        LXI         D,attribute_list_byte_1
        CALL        print_attribute_list_part
        INX         H
        MOV         A,M
        LXI         D,attribute_list_byte_2
        CALL        print_attribute_list_part
        INX         H
        MOV         A,M
        LXI         D,attribute_list_byte_3
        CALL        print_attribute_list_part
        CALL        print_newline
        JMP         list_next_file


;//////////////////////////////////////////////////////////////////////////////

print_attribute_list_part:
        ;
        ; Prepare to print attributes if any is set
        ;
        MOV         B,A
        ANA         A
        RZ
d_print_next_atribute:
        ;
        ; Get bitmask of attribute
        ;
        LDAX        D
        ANA         A
        RZ
        ;
        ; Check if attribute bit is set and print its tag if so
        ;
        ANA         B
        INX         D
        LDAX        D
        INX         D
        CNZ         print_char
        JMP         d_print_next_atribute


;//////////////////////////////////////////////////////////////////////////////

abort_listing:
        ANA         A
        STC
        JNZ         exit_program

;//////////////////////////////////////////////////////////////////////////////

end_of_directory:
        ;
        ; Print overal block count of files on disk
        ;
        MVI         B,10
        CALL        print_spaces
        LHLD        total_block_count
        CALL        print_word
        CALL        print_newline
        ;
        ; Count blocks reserved in mapfile
        ;
        LXI         H,0
        SHLD        total_block_count
        LXI         B,1*DISK_TRACK + 1*DISK_SECTOR
        CALL        d_add_bits_in_sector
        LXI         B,1*DISK_TRACK + 2*DISK_SECTOR
        CALL        d_add_bits_in_sector
        ;
        ; Print number of blocks reserved
        ;
        CALL        print_newline
        LXI         D,map_status_str
        CALL        print_partial_str
        LHLD        total_block_count
        CALL        print_word
        LXI         D,d_blocks_used_str
        CALL        print_str
        JMP         file_listing_end


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Calculate file size based on HL blocks used and final block size DE
        ;
d_calculate_file_size:
        ;
        ; Check for edge-case where file is completely empty
        ;
        MOV         A,L
        ORA         H
        JZ          block_count_ready
        ;
        ; Subtract 1 from HL since we are adding the last block size separately
        ;
        DCX         H
        ;
        ; Multiply full block count with 256, while adding final block size DE
        ;
        XRA         A
        MOV         A,L
        ADD         D
        STA         big_number+1
        MOV         A,H
        ACI         0
        STA         big_number
        MOV         A,E
        STA         big_number+2
        RET


;//////////////////////////////////////////////////////////////////////////////

d_add_bits_in_sector:
        ;
        ; Read sector from disk
        ;
        LXI         H,input_data_buffer
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DDSRDW
        JC          exit_program
        ;
        ; Prepare to count bits in all 256 bytes
        ;
        LXI         D,0
        MVI         B,0
d_count_bits_in_next_byte:
        ;
        ; Set up bitmask to count bits in byte
        ;
        MVI         C,080H
        MOV         A,C
d_count_next_bit_in_byte:
        ANA         M
        JZ          d_done_counting_bit
        INX         D
d_done_counting_bit:
        ;
        ; Advance bitmask to next bit
        ;
        MOV         A,C
        RAR
        MOV         C,A
        JNC         d_count_next_bit_in_byte
        ;
        ; Advance to next byte of sector
        ;
        INX         H
        DCR         B
        JNZ         d_count_bits_in_next_byte
        ;
        ; Add bitcount to total count
        ;
        LHLD        total_block_count
        DAD         D
        SHLD        total_block_count
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: List files on single-sided IBM disk
;//
;//////////////////////////////////////////////////////////////////////////////

ibm_file_signature:
        DB          'HDR1'
ibm_deleted_signature:
        DB          'DDR1'

ibm_file_parameter_indexes:
        DB          01CH
        DB          022H
        DB          02AH
        DB          02FH
        DB          042H
        DB          04AH

lines_left_on_page_counter:
        DB          24

first_ibm_file_found_flag:
        DB          FALSE


;//////////////////////////////////////////////////////////////////////////////

use_ibm_sssd_format:
        ;
        ; Prepare directory listing
        ;
        XRA         A
        STA         first_ibm_file_found_flag
        ;
        ; List all active IBM file entries, starting at sector 8
        ;
        LXI         B,0*DISK_TRACK + 8*DISK_SECTOR
get_ibm_file:
        ;
        ; Read file entry, ignore if deleted sector
        ;
        LXI         H,input_data_buffer
        SHLD        file_entry_ptr
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DSRAW
        JNC         list_ibm_file
        CPI         ERROR_20
        STC
        JNZ         exit_program
list_next_ibm_file:
        ;
        ; Advance to next file entry
        ;
        MOV         A,C
        CPI         26
        INX         B
        JNZ         get_ibm_file
        CALL        print_newline
        JMP         exit_program

list_ibm_file:
        ;
        ; Check if file is active
        ;
        LHLD        file_entry_ptr
        LXI         D,ibm_deleted_signature
        CALL        compare_ibm_signature
        JZ          list_next_ibm_file
        LXI         D,ibm_file_signature
        CALL        compare_ibm_signature
        JNZ         unrecognized_floppy_format
        ;
        ; Print header and set flag if first file to be listed
        ;
        LDA         first_ibm_file_found_flag
        ORA         A
        JNZ         list_ibm_file_data
        CALL        print_newline
        LXI         D,ibm_dir_header_str
        CALL        print_str
        MVI         A,TRUE
        STA         first_ibm_file_found_flag
list_ibm_file_data:
        ;
        ; Prepare file entry data for printing
        ;
        MVI         A,CR
        STA         input_data_buffer + 00DH
        STA         input_data_buffer + 01BH
        STA         input_data_buffer + 021H
        STA         input_data_buffer + 027H
        STA         input_data_buffer + 02BH
        STA         input_data_buffer + 035H
        STA         input_data_buffer + 048H
        STA         input_data_buffer + 04FH
        MVI         A,'/'
        STA         input_data_buffer + 01EH
        STA         input_data_buffer + 024H
        STA         input_data_buffer + 04CH
        ;
        ; Print sector number
        ;
        CALL        print_newline
        MOV         L,C
        MVI         H,000H
        PUSH        B
        CALL        print_word
        MVI         B,3
        CALL        print_spaces
        ;
        ; Print filename
        ;
        LXI         D,input_data_buffer + 005H
        CALL        print_partial_str
        MVI         B,2
        CALL        print_spaces
        ;
        ; Print record length
        ;
        LXI         D,input_data_buffer + 018H
        MVI         C,3
print_next_ibm_record_len_char:
        LDAX        D
        CALL        print_char
        INX         D
        DCR         C
        JNZ         print_next_ibm_record_len_char
        ;
        ; Print remaining file parameters using list of indexes
        ;
        MVI         C,6
        LXI         H,ibm_file_parameter_indexes
print_next_ibm_record_param:
        MVI         B,2
        CALL        print_spaces
        ;
        ; Point to parameter using current index
        ;
        LXI         D,input_data_buffer
        PUSH        H
        MOV         L,M
        MVI         H,000H
        DAD         D
        XCHG
        POP         H
        ;
        ; Print parameter and advance to next index
        ;
        CALL        print_partial_str
        INX         H
        DCR         C
        JNZ         print_next_ibm_record_param
        ;
        ; Done listing IBM file
        ;
        POP         B
        JMP         list_next_ibm_file


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: List files on double-sided IBM disk
;//
;//////////////////////////////////////////////////////////////////////////////

ibm_second_file_flag:
        DB          FALSE


;//////////////////////////////////////////////////////////////////////////////

use_ibm_dsdd_format:
        ;
        ; Prepare directory listing
        ;
        XRA         A
        STA         first_ibm_file_found_flag
        ;
        ; List all active IBM file entries, starting at sector 8
        ;
        LXI         B,0*DISK_TRACK + 8*DISK_SECTOR
i_get_ibm_file:
        ;
        ; First file of next sector
        ;
        XRA         A
        STA         ibm_second_file_flag
        ;
        ; Read file entry, ignore if deleted sector
        ;
        LXI         H,input_data_buffer
        SHLD        file_entry_ptr
        LDA         directory_file_fcb + FCB_DRVNR
        CALL        DDSRAW
        JNC         i_list_ibm_file
        CPI         ERROR_20
        STC
        JNZ         exit_program
i_list_next_ibm_file:
        ;
        ; Advance to next file entry
        ;
        INR         C
        MOV         A,C
        CPI         26+1
        JC          i_get_ibm_file
        ;
        ; Advance to second head if done with first head
        ;
        MOV         A,B
        ANA         A
        JM          i_ibm_listing_done
        MVI         C,1
        MVI         B,0 + DISK_HEAD_1
        JMP         i_get_ibm_file

i_ibm_listing_done:
        CALL        print_newline
        JMP         exit_program

i_list_ibm_file:
        ;
        ; Check if file is active
        ;
        LHLD        file_entry_ptr
        LXI         D,ibm_deleted_signature
        CALL        compare_ibm_signature
        JZ          i_list_ibm_second_file
        LXI         D,ibm_file_signature
        CALL        compare_ibm_signature
        JNZ         unrecognized_floppy_format
        ;
        ; Print header and set flag if first file to be listed
        ;
        LDA         first_ibm_file_found_flag
        ORA         A
        JNZ         i_list_ibm_file_data
        CALL        print_newline
        LXI         D,ibm_dir_header_str
        CALL        print_str
        MVI         A,TRUE
        STA         first_ibm_file_found_flag
i_list_ibm_file_data:
        ;
        ; Prepare file entry data for printing
        ;
        MVI         A,CR
        LHLD        file_entry_ptr
        XCHG
        LXI         H,00DH
        DAD         D
        MOV         M,A
        LXI         H,01BH
        DAD         D
        MOV         M,A
        LXI         H,021H
        DAD         D
        MOV         M,A
        LXI         H,027H
        DAD         D
        MOV         M,A
        LXI         H,02BH
        DAD         D
        MOV         M,A
        LXI         H,035H
        DAD         D
        MOV         M,A
        LXI         H,048H
        DAD         D
        MOV         M,A
        LXI         H,04FH
        DAD         D
        MOV         M,A
        ;
        ; Print left margin
        ;
        CALL        print_newline
        PUSH        B
        MVI         B,10
        CALL        print_spaces
        ;
        ; Print filename
        ;
        LHLD        file_entry_ptr
        LXI         D,005H
        DAD         D
        XCHG
        CALL        print_partial_str
        MVI         B,2
        CALL        print_spaces
        ;
        ; Print record length
        ;
        LHLD        file_entry_ptr
        LXI         D,018H
        DAD         D
        XCHG
        MVI         C,3
i_print_next_ibm_record_len_char:
        LDAX        D
        CALL        print_char
        INX         D
        DCR         C
        JNZ         i_print_next_ibm_record_len_char
        ;
        ; Print remaining file parameters using list of indexes
        ;
        MVI         C,6
        LXI         H,ibm_file_parameter_indexes
i_print_next_ibm_record_param:
        MVI         B,2
        CALL        print_spaces
        ;
        ; Point to parameter using current index
        ;
        XCHG
        LHLD        file_entry_ptr
        XCHG
        PUSH        H
        MOV         L,M
        MVI         H,000H
        DAD         D
        XCHG
        POP         H
        ;
        ; Print parameter and advance to next index
        ;
        CALL        print_partial_str
        INX         H
        DCR         C
        JNZ         i_print_next_ibm_record_param
        ;
        ; Done listing IBM file
        ;
        POP         B
i_list_ibm_second_file:
        ;
        ; Check for first head, this is single-density so one file per sector
        ;
        MOV         A,B
        ANA         A
        JP          i_list_next_ibm_file
        ;
        ; Otherwise, check if second file has been listed
        ;
        LDA         ibm_second_file_flag
        ANA         A
        JNZ         i_get_ibm_file
        ;
        ; If not, list second file of double-density sector
        ;
        MVI         A,TRUE
        STA         ibm_second_file_flag
        LHLD        file_entry_ptr
        LXI         D,080H
        DAD         D
        SHLD        file_entry_ptr
        JMP         i_list_ibm_file


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines
;//
;//////////////////////////////////////////////////////////////////////////////

first_digit_found_flag:
        DB          FALSE
decimal_magnitude_ptr:
        DW          00000H

big_number_backup:
        DB          000H,000H,000H
big_number:
        DB          000H,000H,000H


;//////////////////////////////////////

print_big_number:
        MVI         A,' '
        CALL        print_char
        XRA         A
        STA         first_digit_found_flag
        ;
        ; The case of zero is handled separately to save on time
        ;
        LXI         H,big_number
        ORA         M
        INX         H
        ORA         M
        INX         H
        ORA         M
        JZ          big_number_is_zero
        ;
        ; Set up to divide with magnitudes to produce a 6 digit decimal
        ;
        MVI         A,6
        LXI         H,decimal_magnitude_list+2
get_next_decimal_digit:
        ;
        ; Save pointer to current decimal magnitude constant
        ;
        SHLD        decimal_magnitude_ptr
        ;
        ; Prepare division of next decimal magnitude
        ;
        PUSH        PSW
        LXI         D,big_number+2
        MVI         B,'0'
subtract_magnitude_const:
        PUSH        D
        ;
        ; Save big number in case next subtraction underflows
        ;
        LHLD        big_number+1
        SHLD        big_number_backup+1
        LDA         big_number
        STA         big_number_backup
        ;
        ; Subtract decimal magnitude using addition and negative constant
        ;
        LHLD        decimal_magnitude_ptr
        MVI         C,3
        XRA         A
subtract_next_bits:
        ;
        ; Subtract next 8 bit part of decimal magnitude from big number
        ;
        LDAX        D
        ADC         M
        STAX        D
        ;
        ; Advance to next 8 bits
        ;
        PUSH        PSW
        DCR         C
        JZ          single_subtraction_done
        DCX         H
        DCX         D
        POP         PSW
        JMP         subtract_next_bits

single_subtraction_done:
        ;
        ; Check if subtraction underflowed, meaning the division is done
        ;
        POP         PSW
        POP         D
        JNC         single_dvision_done
        ;
        ; If not done, add one to decimal digit and continue division
        ;
        INR         B
        JMP         subtract_magnitude_const

single_dvision_done:
        ;
        ; Revert the underflowing subtraction, to get the proper remainder
        ;
        LHLD        big_number_backup+1
        SHLD        big_number+1
        LDA         big_number_backup
        STA         big_number
        ;
        ; Recover decimal digit and make sure leading zeroes are blanked
        ;
        MOV         A,B
        CPI         '0'
        JNZ         non_zero_digit_found
        LDA         first_digit_found_flag
        ORA         A
        JNZ         include_next_digit
        MVI         A,' '
print_next_big_number_digit:
        CALL        print_char
        POP         PSW
        DCR         A
        RZ
        ;
        ; Advance to magnitude constant for next decimal digit
        ;
        LHLD        decimal_magnitude_ptr
        LXI         D,3
        DAD         D
        JMP         get_next_decimal_digit

non_zero_digit_found:
        MVI         A,TRUE
        STA         first_digit_found_flag
include_next_digit:
        ;
        ; Recover decimal digit again, for printing
        ;
        MOV         A,B
        JMP         print_next_big_number_digit


;//////////////////////////////////////

big_number_is_zero:
        ;
        ; Just print a single zero with no further calculations
        ;
        MVI         B,5
        CALL        print_spaces
        MVI         A,'0'
        JMP         print_char


;//////////////////////////////////////

        ;
        ; NOTE: negative magnitude constants due to using additions to subtract
        ;
decimal_magnitude_list:
        DB          0FEH,079H,060H
        DB          0FFH,0D8H,0F0H
        DB          0FFH,0FCH,018H
        DB          0FFH,0FFH,09CH
        DB          0FFH,0FFH,0F6H
        DB          0FFH,0FFH,0FFH


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Compare 4-character strings pointed to by DE and HL
        ;
compare_ibm_signature:
        PUSH        H
        PUSH        B
        LHLD        file_entry_ptr
        MVI         B,4
compare_next_ibm_sig_char:
        ;
        ; Compare current character
        ;
        LDAX        D
        CMP         M
        JNZ         ibm_sig_comparasion_done
        ;
        ; Advance to next character
        ;
        DCR         B
        JZ          ibm_sig_comparasion_done
        INX         H
        INX         D
        JMP         compare_next_ibm_sig_char

ibm_sig_comparasion_done:
        POP         B
        POP         H
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Convert character in A to uppercase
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
        ; Print string pointed to by HL
        ;
print_str:
        ;
        ; Print the string itself
        ;
        PUSH        H
        LHLD        SO_FCB
        CALL        PUT
        POP         H
        JC          exit_program
        ;
        ; Advance lines left counter if console output
        ;
        LDA         use_console_flag
        ORA         A
        RZ
        LXI         H,lines_left_on_page_counter
        DCR         M
        RNZ
        MVI         M,24
        ;
        ; Prompt for user when the screen is full, break if abort-key pressed
        ;
        MVI         A,CR
        CALL        TTO
        CALL        TTI
        CALL        to_uppercase
        CPI         'Q'
        JZ          file_listing_end
        XRA         A
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print string pinted to by HL without cartridge return and newline
        ;
print_partial_str:
        PUSH        H
        LHLD        SO_FCB
        CALL        PUTSTR
        JMP         print_end


;//////////////////////////////////////

        ;
        ; Print single cartridge return and newline
        ;
print_newline:
        PUSH        D
        LXI         D,newline_str
        CALL        print_str
        POP         D
        RET


;//////////////////////////////////////

        ;
        ; Print single character in A
        ;
print_char:
        PUSH        H
        LHLD        SO_FCB
        CALL        OUTCHAR
print_end:
        POP         H
        JC          exit_program
        RET


;//////////////////////////////////////

        ;
        ; Get next input character from CI into A
        ;
get_next_char:
        PUSH        H
        LHLD        CI_FCB
        CALL        INCHAR
        STA         input_char
        JMP         print_end


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print B number of spaces
        ;
print_spaces:
        MVI         A,' '
        CALL        print_char
        DCR         B
        JNZ         print_spaces
        RET


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print 16-bit binary in HL as decimal
        ;
print_word:
        MOV         A,L
        STA         big_number+2
        MOV         A,H
        STA         big_number+1
        XRA         A
        STA         big_number
        JMP         print_big_number


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program: Termination
;//
;//////////////////////////////////////////////////////////////////////////////

exit_program:
        LHLD        sp_backup
        SPHL
        LHLD        SO_FCB_backup
        SHLD        SO_FCB
        RET


;//////////////////////////////////////

unrecognized_floppy_format:
        LXI         D,newline_str
        CALL        print_str
        LXI         D,invalid_disk_format_str
        CALL        print_str
        JMP         exit_program


;//////////////////////////////////////

invalid_drive:
        LXI         D,invalid_drive_str
        CALL        print_str
        JMP         exit_program


;//////////////////////////////////////

file_listing_end:
        CALL        print_newline
        JMP         exit_program


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings
;//
;//////////////////////////////////////////////////////////////////////////////

dir_label_str:
        DB          'DIRECTORY OF '
        DS          10
        DB          CR
tos_dir_header_str:
        DB          'NAME  .EXT   BLKS    LENGTH ATTR'
newline_str:
        DB          CR
invalid_drive_str:
        DB          'IMPROPER UNIT SPECIFICATION',CR
d_blocks_used_str:
        DB          '/3926 BLOCKS USED',CR
ibm_dir_header_str:
        DB          ' SECTOR   FILENAME  REC   BOE    EOE   P  CRDATE  EXDATE   EOD',CR
map_status_str:
        DB          'MAP STATUS',CR
blocks_used_str:
        DB          '/2002 BLOCKS USED',CR
invalid_disk_format_str:
        DB          'UNRECOGNIZED DISKETTE FORMAT',CR
