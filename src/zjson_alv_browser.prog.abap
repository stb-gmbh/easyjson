REPORT zjson_alv_browser.

* Read-only browser for dynamically generated deep ABAP data.
* Requires /UI2/CL_JSON with public GENERATE method, SAP GUI and SALV.
* Navigation: double-click an object/array; Back closes the detail popup.
* JSON property names are mapped to ABAP component names by GENERATE.
* Null and boolean presentation follows the installed /UI2/CL_JSON version.

PARAMETERS p_file TYPE string LOWER CASE OBLIGATORY.
SELECTION-SCREEN COMMENT /1(79) lbl_enc.
PARAMETERS p_enc TYPE abap_encoding DEFAULT '1160' OBLIGATORY.

CLASS lcl_browser DEFINITION.
  PUBLIC SECTION.
    METHODS display IMPORTING ir_node TYPE REF TO data
                              iv_path TYPE string DEFAULT '$'
                              iv_popup TYPE abap_bool DEFAULT abap_false
                    RAISING cx_salv_msg.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_row,
             node_id TYPE i,
             name TYPE string,
             category TYPE c LENGTH 12,
             count TYPE i,
             value TYPE string,
           END OF ty_row.
    TYPES ty_refs TYPE STANDARD TABLE OF REF TO data WITH DEFAULT KEY.
    DATA rows TYPE STANDARD TABLE OF ty_row WITH DEFAULT KEY.
    DATA targets TYPE ty_refs.
    DATA path TYPE string.
    DATA alv TYPE REF TO cl_salv_table.
    METHODS add IMPORTING ir_node TYPE REF TO data iv_name TYPE string.
    METHODS double_click FOR EVENT double_click OF cl_salv_events_table
                         IMPORTING row column.
    CLASS-METHODS resolve IMPORTING ir_node TYPE REF TO data
                          RETURNING VALUE(rr_node) TYPE REF TO data.
ENDCLASS.

CLASS lcl_browser IMPLEMENTATION.
  METHOD resolve.
    DATA descriptor TYPE REF TO cl_abap_typedescr.
    FIELD-SYMBOLS <node> TYPE any.
    rr_node = ir_node.
    DO 200 TIMES.
      IF rr_node IS NOT BOUND.
        RETURN.
      ENDIF.
      ASSIGN rr_node->* TO <node>.
      descriptor = cl_abap_typedescr=>describe_by_data( <node> ).
      IF descriptor->type_kind <> cl_abap_typedescr=>typekind_dref.
        RETURN.
      ENDIF.
      rr_node = <node>.
    ENDDO.
    CLEAR rr_node.
  ENDMETHOD.

  METHOD add.
    DATA entry TYPE ty_row.
    DATA target TYPE REF TO data.
    DATA descriptor TYPE REF TO cl_abap_typedescr.
    DATA structure TYPE REF TO cl_abap_structdescr.
    FIELD-SYMBOLS <node> TYPE any.
    FIELD-SYMBOLS <table> TYPE ANY TABLE.
    entry-name = iv_name.
    target = resolve( ir_node ).
    APPEND target TO targets.
    entry-node_id = lines( targets ).
    IF target IS NOT BOUND.
      entry-category = 'NULL'.
      entry-value = 'null'.
    ELSE.
      ASSIGN target->* TO <node>.
      descriptor = cl_abap_typedescr=>describe_by_data( <node> ).
      CASE descriptor->kind.
        WHEN cl_abap_typedescr=>kind_struct.
          structure ?= descriptor.
          entry-category = 'Objekt'.
          entry-count = lines( structure->components ).
          entry-value = 'Doppelklick: Felder anzeigen'.
        WHEN cl_abap_typedescr=>kind_table.
          ASSIGN <node> TO <table>.
          entry-category = 'Array'.
          entry-count = lines( <table> ).
          entry-value = 'Doppelklick: Eintraege anzeigen'.
        WHEN cl_abap_typedescr=>kind_elem.
          entry-category = 'Wert'.
          entry-value = |{ <node> }|.
        WHEN OTHERS.
          entry-category = 'Sonstiges'.
          entry-value = 'Datentyp kann nicht dargestellt werden'.
      ENDCASE.
    ENDIF.
    APPEND entry TO rows.
  ENDMETHOD.

  METHOD display.
    DATA target TYPE REF TO data.
    DATA child TYPE REF TO data.
    DATA descriptor TYPE REF TO cl_abap_typedescr.
    DATA structure TYPE REF TO cl_abap_structdescr.
    DATA components TYPE abap_compdescr_tab.
    DATA component TYPE abap_compdescr.
    DATA index TYPE i.
    DATA events TYPE REF TO cl_salv_events_table.
    DATA columns TYPE REF TO cl_salv_columns_table.
    DATA column TYPE REF TO cl_salv_column_table.
    DATA heading TYPE lvc_title.
    DATA error TYPE REF TO cx_root.
    FIELD-SYMBOLS <node> TYPE any.
    FIELD-SYMBOLS <field> TYPE any.
    FIELD-SYMBOLS <table> TYPE ANY TABLE.
    CLEAR: rows, targets.
    path = iv_path.
    target = resolve( ir_node ).
    IF target IS BOUND.
      ASSIGN target->* TO <node>.
      descriptor = cl_abap_typedescr=>describe_by_data( <node> ).
      CASE descriptor->kind.
        WHEN cl_abap_typedescr=>kind_struct.
          structure ?= descriptor.
          components = structure->components.
          LOOP AT components INTO component.
            ASSIGN COMPONENT component-name OF STRUCTURE <node> TO <field>.
            IF sy-subrc = 0.
              GET REFERENCE OF <field> INTO child.
              add( ir_node = child iv_name = CONV string( component-name ) ).
            ENDIF.
          ENDLOOP.
        WHEN cl_abap_typedescr=>kind_table.
          ASSIGN <node> TO <table>.
          LOOP AT <table> ASSIGNING <field>.
            index = index + 1.
            GET REFERENCE OF <field> INTO child.
            add( ir_node = child iv_name = |[{ index }]| ).
          ENDLOOP.
        WHEN OTHERS.
          add( ir_node = target iv_name = 'Wert' ).
      ENDCASE.
    ELSE.
      add( ir_node = target iv_name = 'Wert' ).
    ENDIF.
    IF rows IS INITIAL.
      MESSAGE 'Dieses Objekt bzw. Array ist leer' TYPE 'S'.
      RETURN.
    ENDIF.
    cl_salv_table=>factory( IMPORTING r_salv_table = alv
                            CHANGING t_table = rows ).
    alv->get_functions( )->set_all( abap_true ).
    alv->get_display_settings( )->set_striped_pattern( abap_true ).
    heading = |{ path } - Doppelklick fuer Details|.
    alv->get_display_settings( )->set_list_header( heading ).
    columns = alv->get_columns( ).
    columns->set_optimize( abap_true ).
    TRY.
        column ?= columns->get_column( 'NODE_ID' ).
        column->set_technical( abap_true ).
        column ?= columns->get_column( 'NAME' ).
        column->set_short_text( 'Feld/Index' ).
        column->set_medium_text( 'Feld / Array-Index' ).
        column->set_long_text( 'Feldname / Array-Index (ab 1)' ).
        column ?= columns->get_column( 'CATEGORY' ).
        column->set_short_text( 'Typ' ).
        column->set_medium_text( 'Typ' ).
        column->set_long_text( 'Datentyp' ).
        column ?= columns->get_column( 'COUNT' ).
        column->set_short_text( 'Anzahl' ).
        column->set_medium_text( 'Anzahl' ).
        column->set_long_text( 'Anzahl Felder / Eintraege' ).
        column ?= columns->get_column( 'VALUE' ).
        column->set_short_text( 'Wert' ).
        column->set_medium_text( 'Wert / Navigation' ).
        column->set_long_text( 'Wert / Navigation (Doppelklick)' ).
        column->set_optimized( abap_false ).
        column->set_output_length( 90 ).
      CATCH cx_salv_not_found INTO error.
        MESSAGE error->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
    events = alv->get_event( ).
    SET HANDLER double_click FOR events.
    IF iv_popup = abap_true.
      alv->set_screen_popup( start_column = 5 end_column = 155
                             start_line = 2 end_line = 28 ).
    ENDIF.
    alv->display( ).
  ENDMETHOD.

  METHOD double_click.
    DATA entry TYPE ty_row.
    DATA target TYPE REF TO data.
    DATA browser TYPE REF TO lcl_browser.
    DATA descriptor TYPE REF TO cl_abap_typedescr.
    DATA next_path TYPE string.
    DATA error TYPE REF TO cx_root.
    FIELD-SYMBOLS <node> TYPE any.
    READ TABLE rows INDEX row INTO entry.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    READ TABLE targets INDEX entry-node_id INTO target.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    next_path = |{ path }/{ entry-name }|.
    TRY.
        IF target IS BOUND.
          ASSIGN target->* TO <node>.
          descriptor = cl_abap_typedescr=>describe_by_data( <node> ).
          IF descriptor->kind = cl_abap_typedescr=>kind_struct OR
             descriptor->kind = cl_abap_typedescr=>kind_table.
            CREATE OBJECT browser.
            browser->display( ir_node = target iv_path = next_path
                              iv_popup = abap_true ).
            RETURN.
          ENDIF.
        ENDIF.
        cl_demo_output=>write_text( next_path ).
        cl_demo_output=>write_text( entry-value ).
        cl_demo_output=>display( ).
      CATCH cx_root INTO error.
        MESSAGE error->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.

INITIALIZATION.
  lbl_enc = 'Eingabe-Codepage: 1160 = Windows-1252, 4110 = UTF-8'.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  DATA files TYPE filetable.
  DATA rc TYPE i.
  cl_gui_frontend_services=>file_open_dialog(
    EXPORTING window_title = 'JSON-Datei auswaehlen'
              default_extension = 'json'
              file_filter = 'JSON / Text (*.json;*.txt)|*.json;*.txt|'
    CHANGING file_table = files rc = rc
    EXCEPTIONS OTHERS = 1 ).
  IF sy-subrc = 0 AND rc > 0.
    READ TABLE files INDEX 1 INTO DATA(file).
    p_file = file-filename.
  ENDIF.

START-OF-SELECTION.
  DATA binary TYPE solix_tab.
  DATA length TYPE i.
  DATA raw TYPE xstring.
  DATA json TYPE string.
  DATA encoding TYPE abap_encoding.
  DATA converter TYPE REF TO cl_abap_conv_in_ce.
  DATA deep_data TYPE REF TO data.
  DATA viewer TYPE REF TO lcl_browser.
  DATA failure TYPE REF TO cx_root.
  IF sy-batch = abap_true.
    MESSAGE 'Dieser Report benoetigt SAP GUI' TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.
  TRY.
      cl_gui_frontend_services=>gui_upload(
        EXPORTING filename = p_file filetype = 'BIN'
        IMPORTING filelength = length
        CHANGING data_tab = binary EXCEPTIONS OTHERS = 1 ).
      IF sy-subrc <> 0.
        MESSAGE 'Datei konnte nicht gelesen werden' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
        EXPORTING input_length = length
        IMPORTING buffer = raw
        TABLES binary_tab = binary EXCEPTIONS OTHERS = 1.
      IF sy-subrc <> 0.
        MESSAGE 'Dateikonvertierung fehlgeschlagen' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      encoding = p_enc.
      IF xstrlen( raw ) >= 3.
        IF raw(3) = 'EFBBBF'.
          raw = raw+3.
          encoding = '4110'.
        ENDIF.
      ENDIF.
      converter = cl_abap_conv_in_ce=>create(
        encoding = encoding input = raw ignore_cerr = abap_false ).
      converter->read( IMPORTING data = json ).
      IF json IS INITIAL.
        MESSAGE 'Die Datei ist leer' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      deep_data = /ui2/cl_json=>generate( json = json ).
      IF deep_data IS NOT BOUND.
        MESSAGE 'JSON konnte nicht in tiefe Daten eingelesen werden'
          TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      CREATE OBJECT viewer.
      viewer->display( deep_data ).
    CATCH cx_root INTO failure.
      MESSAGE failure->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
  ENDTRY.
