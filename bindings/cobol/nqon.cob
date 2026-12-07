      * SPDX-License-Identifier: Apache-2.0
       IDENTIFICATION DIVISION.
       PROGRAM-ID. NQONTEST.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 WS-DOC     PIC X(96) VALUE
          'name=demo version=> private=true packages{forge=">"}'.
       01 WS-LEN     PIC 9(9) COMP-5 VALUE 52.
       01 WS-RC      PIC S9(9) COMP-5 VALUE 0.
       PROCEDURE DIVISION.
           CALL "nqon_c_validate" USING
               BY REFERENCE WS-DOC
               BY VALUE WS-LEN
               RETURNING WS-RC.
           IF WS-RC NOT = 0
               DISPLAY "COBOL_FAILED"
               STOP RUN RETURNING 1
           END-IF.
           DISPLAY "COBOL_BINDINGS_OK".
           STOP RUN.
