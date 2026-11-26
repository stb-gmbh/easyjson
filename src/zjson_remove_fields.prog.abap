REPORT zjson_remove_fields.

* SAP GUI report, ABAP 7.40 SP08 or later; /UI2/CL_JSON required.
* The document is scanned as text, never mapped to a business structure.
* /UI2/CL_JSON is used ONLY to decode individual JSON property names.
* Ranges apply to direct children of the named root section. Array items
* of that section are treated alike. Selecting a container deletes it whole.
* Empty selections never remove anything. EQ matches case-sensitively;
* CP follows ABAP range semantics (normally case-insensitive).

DATA gv_field TYPE c LENGTH 255.
PARAMETERS p_file TYPE string LOWER CASE OBLIGATORY.
SELECTION-SCREEN COMMENT /1(79) lbl_enc.
PARAMETERS p_enc TYPE abap_encoding DEFAULT '1160' OBLIGATORY.
SELECTION-SCREEN SKIP.
SELECTION-SCREEN COMMENT /1(79) lbl_rep.
SELECT-OPTIONS s_rep FOR gv_field LOWER CASE NO INTERVALS.
SELECTION-SCREEN COMMENT /1(79) lbl_emp.
SELECT-OPTIONS s_emp FOR gv_field LOWER CASE NO INTERVALS.
SELECTION-SCREEN COMMENT /1(79) lbl_cash.
SELECT-OPTIONS s_cash FOR gv_field LOWER CASE NO INTERVALS.
SELECTION-SCREEN COMMENT /1(79) lbl_exp.
SELECT-OPTIONS s_exp FOR gv_field LOWER CASE NO INTERVALS.
SELECTION-SCREEN COMMENT /1(79) lbl_trav.
SELECT-OPTIONS s_trav FOR gv_field LOWER CASE NO INTERVALS.
PARAMETERS p_save AS CHECKBOX DEFAULT 'X'.

CLASS lcx_json DEFINITION INHERITING FROM cx_static_check.
  PUBLIC SECTION.
    DATA detail TYPE string.
    METHODS constructor IMPORTING iv_detail TYPE string.
ENDCLASS.
CLASS lcx_json IMPLEMENTATION.
  METHOD constructor.
    super->constructor( ).
    detail = iv_detail.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_json DEFINITION.
  PUBLIC SECTION.
    DATA removed TYPE i READ-ONLY.
    METHODS run IMPORTING iv_text TYPE string
                RETURNING VALUE(rv_text) TYPE string RAISING lcx_json.
  PRIVATE SECTION.
    DATA source TYPE string.
    DATA pos TYPE i.
    DATA size TYPE i.
    METHODS ws.
    METHODS fail IMPORTING iv_reason TYPE string RAISING lcx_json.
    METHODS string_token RETURNING VALUE(rv_token) TYPE string
                         RAISING lcx_json.
    METHODS value IMPORTING iv_section TYPE string iv_level TYPE i
                            iv_depth TYPE i
                  RETURNING VALUE(rv_text) TYPE string RAISING lcx_json.
    METHODS drop IMPORTING iv_section TYPE string iv_key TYPE string
                 RETURNING VALUE(rv_drop) TYPE abap_bool.
ENDCLASS.

CLASS lcl_json IMPLEMENTATION.
  METHOD fail.
    RAISE EXCEPTION TYPE lcx_json
      EXPORTING iv_detail = |{ iv_reason } (Zeichenposition { pos + 1 })|.
  ENDMETHOD.

  METHOD ws.
    WHILE pos < size.
      IF source+pos(1) = space OR
         source+pos(1) = cl_abap_char_utilities=>horizontal_tab OR
         source+pos(1) = cl_abap_char_utilities=>newline OR
         source+pos(1) = cl_abap_char_utilities=>cr_lf(1).
        pos = pos + 1.
      ELSE.
        EXIT.
      ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD string_token.
    DATA start TYPE i.
    DATA count TYPE i.
    DATA hex TYPE c LENGTH 4.
    start = pos.
    IF pos >= size.
      fail( 'JSON-String erwartet' ).
    ENDIF.
    IF source+pos(1) <> '"'.
      fail( 'JSON-String erwartet' ).
    ENDIF.
    pos = pos + 1.
    WHILE pos < size.
      CASE source+pos(1).
        WHEN '"'.
          pos = pos + 1.
          count = pos - start.
          rv_token = source+start(count).
          RETURN.
        WHEN '\'.
          pos = pos + 1.
          IF pos >= size.
            fail( 'Unvollstaendige Escape-Sequenz' ).
          ENDIF.
          CASE source+pos(1).
            WHEN '"' OR '\' OR '/' OR 'b' OR 'f' OR 'n' OR 'r' OR 't'.
              pos = pos + 1.
            WHEN 'u'.
              pos = pos + 1.
              IF pos + 4 > size.
                fail( 'Unvollstaendiges Unicode-Escape' ).
              ENDIF.
              hex = source+pos(4).
              IF hex CN '0123456789abcdefABCDEF'.
                fail( 'Ungueltiges Unicode-Escape' ).
              ENDIF.
              pos = pos + 4.
            WHEN OTHERS.
              fail( 'Ungueltige Escape-Sequenz' ).
          ENDCASE.
        WHEN OTHERS.
          IF source+pos(1) < space.
            fail( 'Steuerzeichen im JSON-String' ).
          ENDIF.
          pos = pos + 1.
      ENDCASE.
    ENDWHILE.
    fail( 'JSON-String nicht abgeschlossen' ).
  ENDMETHOD.

  METHOD drop.
    rv_drop = abap_false.
    CASE iv_section.
      WHEN 'report'.
        IF s_rep[] IS NOT INITIAL AND iv_key IN s_rep.
          rv_drop = abap_true.
        ENDIF.
      WHEN 'employee'.
        IF s_emp[] IS NOT INITIAL AND iv_key IN s_emp.
          rv_drop = abap_true.
        ENDIF.
      WHEN 'cashAdvanceApplication'.
        IF s_cash[] IS NOT INITIAL AND iv_key IN s_cash.
          rv_drop = abap_true.
        ENDIF.
      WHEN 'expenseEntry'.
        IF s_exp[] IS NOT INITIAL AND iv_key IN s_exp.
          rv_drop = abap_true.
        ENDIF.
      WHEN 'travelAllowances'.
        IF s_trav[] IS NOT INITIAL AND iv_key IN s_trav.
          rv_drop = abap_true.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD value.
    DATA token TYPE string.
    DATA key TYPE string.
    DATA child TYPE string.
    DATA section TYPE string.
    DATA level TYPE i.
    DATA close_char TYPE c LENGTH 1.
    DATA is_object TYPE abap_bool.
    DATA first TYPE abap_bool.
    DATA remove TYPE abap_bool.
    DATA start TYPE i.
    DATA count TYPE i.
    DATA error TYPE REF TO cx_root.
    IF iv_depth > 200.
      fail( 'Maximale Verschachtelungstiefe 200 ueberschritten' ).
    ENDIF.
    ws( ).
    IF pos >= size.
      fail( 'JSON-Wert erwartet' ).
    ENDIF.
    CASE source+pos(1).
      WHEN '{' OR '['.
        is_object = boolc( source+pos(1) = '{' ).
        rv_text = source+pos(1).
        IF is_object = abap_true.
          close_char = '}'.
        ELSE.
          close_char = ']'.
        ENDIF.
        pos = pos + 1.
        first = abap_true.
        ws( ).
        IF pos < size.
          IF source+pos(1) = close_char.
            pos = pos + 1.
            rv_text = rv_text && close_char.
            RETURN.
          ENDIF.
        ENDIF.
        DO.
          CLEAR: key, token, remove.
          section = iv_section.
          level = iv_level.
          IF is_object = abap_true.
            ws( ).
            token = string_token( ).
            TRY.
                /ui2/cl_json=>deserialize( EXPORTING json = token
                                           CHANGING data = key ).
              CATCH cx_root INTO error.
                fail( |Feldname ungueltig: { error->get_text( ) }| ).
            ENDTRY.
            ws( ).
            IF pos >= size.
              fail( 'Doppelpunkt erwartet' ).
            ENDIF.
            IF source+pos(1) <> ':'.
              fail( 'Doppelpunkt erwartet' ).
            ENDIF.
            pos = pos + 1.
            IF iv_level = 0.
              section = key.
            ELSEIF iv_level = 1.
              remove = drop( iv_section = iv_section iv_key = key ).
            ENDIF.
            level = iv_level + 1.
          ENDIF.
          child = value( iv_section = section iv_level = level
                         iv_depth = iv_depth + 1 ).
          IF remove = abap_true.
            removed = removed + 1.
          ELSE.
            IF first = abap_false.
              rv_text = rv_text && ','.
            ENDIF.
            IF is_object = abap_true.
              rv_text = rv_text && token && ':'.
            ENDIF.
            rv_text = rv_text && child.
            first = abap_false.
          ENDIF.
          ws( ).
          IF pos >= size.
            fail( 'Objekt oder Array nicht abgeschlossen' ).
          ENDIF.
          IF source+pos(1) = close_char.
            pos = pos + 1.
            EXIT.
          ENDIF.
          IF source+pos(1) <> ','.
            fail( 'Komma erwartet' ).
          ENDIF.
          pos = pos + 1.
        ENDDO.
        rv_text = rv_text && close_char.
      WHEN '"'.
        rv_text = string_token( ).
      WHEN OTHERS.
        start = pos.
        WHILE pos < size.
          IF source+pos(1) CA ',]} ' OR
             source+pos(1) = cl_abap_char_utilities=>horizontal_tab OR
             source+pos(1) = cl_abap_char_utilities=>newline OR
             source+pos(1) = cl_abap_char_utilities=>cr_lf(1).
            EXIT.
          ENDIF.
          pos = pos + 1.
        ENDWHILE.
        count = pos - start.
        IF count = 0.
          fail( 'JSON-Wert erwartet' ).
        ENDIF.
        rv_text = source+start(count).
        IF rv_text <> 'true' AND rv_text <> 'false' AND rv_text <> 'null'.
          FIND REGEX '^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$'
               IN rv_text.
          IF sy-subrc <> 0.
            fail( 'Ungueltiger JSON-Wert' ).
          ENDIF.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD run.
    source = iv_text.
    size = strlen( source ).
    CLEAR: pos, removed.
    ws( ).
    IF pos >= size.
      fail( 'Leere Datei' ).
    ENDIF.
    IF source+pos(1) <> '{'.
      fail( 'Als Wurzel wird ein JSON-Objekt erwartet' ).
    ENDIF.
    rv_text = value( iv_section = '' iv_level = 0 iv_depth = 0 ).
    ws( ).
    IF pos <> size.
      fail( 'Zusaetzliche Zeichen nach dem JSON-Objekt' ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_format DEFINITION.
  PUBLIC SECTION.
    CLASS-METHODS pretty IMPORTING iv_json TYPE string
                         RETURNING VALUE(rv_json) TYPE string.
ENDCLASS.
CLASS lcl_format IMPLEMENTATION.
  METHOD pretty.
    DATA offset TYPE i.
    DATA depth TYPE i.
    DATA char TYPE string.
    DATA in_string TYPE abap_bool.
    DATA escaped TYPE abap_bool.
    DATA indent TYPE string.
    DO strlen( iv_json ) TIMES.
      offset = sy-index - 1.
      char = iv_json+offset(1).
      IF in_string = abap_true.
        rv_json = rv_json && char.
        IF escaped = abap_true.
          escaped = abap_false.
        ELSEIF char = '\'.
          escaped = abap_true.
        ELSEIF char = '"'.
          in_string = abap_false.
        ENDIF.
        CONTINUE.
      ENDIF.
      CASE char.
        WHEN '"'.
          in_string = abap_true.
          rv_json = rv_json && char.
        WHEN '{' OR '['.
          depth = depth + 1.
          indent = repeat( val = ` ` occ = depth * 2 ).
          rv_json = rv_json && char && cl_abap_char_utilities=>newline
                    && indent.
        WHEN '}' OR ']'.
          depth = depth - 1.
          indent = repeat( val = ` ` occ = depth * 2 ).
          rv_json = rv_json && cl_abap_char_utilities=>newline
                    && indent && char.
        WHEN ','.
          indent = repeat( val = ` ` occ = depth * 2 ).
          rv_json = rv_json && char && cl_abap_char_utilities=>newline
                    && indent.
        WHEN ':'.
          rv_json = rv_json && `: `.
        WHEN OTHERS.
          rv_json = rv_json && char.
      ENDCASE.
    ENDDO.
  ENDMETHOD.
ENDCLASS.

INITIALIZATION.
  lbl_enc = 'Eingabe-Codepage: 1160 = Windows-1252, 4110 = UTF-8'.
  lbl_rep  = 'report: zu entfernende Felder'.
  lbl_emp  = 'employee: zu entfernende Felder'.
  lbl_cash = 'cashAdvanceApplication: zu entfernende Felder'.
  lbl_exp  = 'expenseEntry: zu entfernende Felder (alle Eintraege)'.
  lbl_trav = 'travelAllowances: zu entfernende Felder (alle Eintraege)'.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  DATA lt_files TYPE filetable.
  DATA lv_rc TYPE i.
  cl_gui_frontend_services=>file_open_dialog(
    EXPORTING window_title = 'JSON-Textdatei auswaehlen'
              default_extension = 'txt'
              file_filter = 'Textdateien (*.txt)|*.txt|'
    CHANGING file_table = lt_files rc = lv_rc
    EXCEPTIONS OTHERS = 1 ).
  IF sy-subrc = 0 AND lv_rc > 0.
    READ TABLE lt_files INDEX 1 INTO DATA(ls_file).
    p_file = ls_file-filename.
  ENDIF.

START-OF-SELECTION.
  DATA lt_binary TYPE solix_tab.
  DATA lv_length TYPE i.
  DATA lv_raw TYPE xstring.
  DATA lv_text TYPE string.
  DATA lv_result TYPE string.
  DATA lv_name TYPE string.
  DATA lv_path TYPE string.
  DATA lv_full TYPE string.
  DATA lv_action TYPE i.
  DATA lo_json TYPE REF TO lcl_json.
  DATA lo_error TYPE REF TO cx_root.
  DATA lo_parse TYPE REF TO lcx_json.
  DATA lv_encoding TYPE abap_encoding.
  DATA lo_converter TYPE REF TO cl_abap_conv_in_ce.
  IF sy-batch = abap_true.
    MESSAGE 'Dieser Report benoetigt eine SAP-GUI-Frontend-Sitzung' TYPE 'S'
      DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.
  TRY.
      cl_gui_frontend_services=>gui_upload(
        EXPORTING filename = p_file filetype = 'BIN'
        IMPORTING filelength = lv_length
        CHANGING data_tab = lt_binary
        EXCEPTIONS OTHERS = 1 ).
      IF sy-subrc <> 0.
        MESSAGE 'Datei konnte nicht gelesen werden' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
        EXPORTING input_length = lv_length
        IMPORTING buffer = lv_raw
        TABLES binary_tab = lt_binary
        EXCEPTIONS OTHERS = 1.
      IF sy-subrc <> 0.
        MESSAGE 'Dateikonvertierung fehlgeschlagen' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      lv_encoding = p_enc.
      IF xstrlen( lv_raw ) >= 3.
        IF lv_raw(3) = 'EFBBBF'.
          lv_raw = lv_raw+3.
          lv_encoding = '4110'.
        ENDIF.
      ENDIF.
      lo_converter = cl_abap_conv_in_ce=>create(
        encoding = lv_encoding input = lv_raw ignore_cerr = abap_false ).
      lo_converter->read( IMPORTING data = lv_text ).
      CREATE OBJECT lo_json.
      lv_result = lo_json->run( lv_text ).
      lv_result = lcl_format=>pretty( lv_result ).
      cl_demo_output=>write_text(
        |Entfernte Felder: { lo_json->removed }| ).
      IF p_save = abap_true.
        cl_demo_output=>write_text(
          'Nach dem Schliessen dieser Vorschau folgt der Speicherdialog.' ).
      ENDIF.
      cl_demo_output=>write_text( lv_result ).
      cl_demo_output=>display( ).
      lv_name = p_file.
      REPLACE REGEX '^.*[\\/]' IN lv_name WITH ''.
      REPLACE REGEX '\.[^.]*$' IN lv_name WITH ''.
      lv_name = lv_name && '_edit.json'.
      IF p_save = abap_true.
        cl_gui_frontend_services=>file_save_dialog(
          EXPORTING window_title = 'Bereinigtes JSON speichern'
                    default_extension = 'json'
                    default_file_name = lv_name
                    file_filter = 'JSON-Dateien (*.json)|*.json|'
          CHANGING filename = lv_name path = lv_path fullpath = lv_full
                   user_action = lv_action
          EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc <> 0.
          MESSAGE 'Speicherdialog konnte nicht geoeffnet werden' TYPE 'S'
            DISPLAY LIKE 'E'.
        ELSEIF lv_action = cl_gui_frontend_services=>action_ok.
          lv_raw = cl_abap_codepage=>convert_to( source = lv_result ).
          CLEAR lt_binary.
          CALL FUNCTION 'SCMS_XSTRING_TO_BINARY'
            EXPORTING buffer = lv_raw
            IMPORTING output_length = lv_length
            TABLES binary_tab = lt_binary.
          cl_gui_frontend_services=>gui_download(
            EXPORTING filename = lv_full filetype = 'BIN'
                      bin_filesize = lv_length
            CHANGING data_tab = lt_binary
            EXCEPTIONS OTHERS = 1 ).
          IF sy-subrc <> 0.
            MESSAGE 'Download fehlgeschlagen' TYPE 'S' DISPLAY LIKE 'E'.
          ELSE.
            MESSAGE 'Bereinigte Datei wurde gespeichert' TYPE 'S'.
          ENDIF.
        ENDIF.
      ENDIF.
    CATCH lcx_json INTO lo_parse.
      MESSAGE lo_parse->detail TYPE 'S' DISPLAY LIKE 'E'.
    CATCH cx_root INTO lo_error.
      MESSAGE lo_error->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
  ENDTRY.
