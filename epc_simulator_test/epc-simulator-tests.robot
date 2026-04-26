*** Settings ***
Documentation    EPC Simulator — 21 test cases covering UE attach/detach, bearer management,
...              traffic control (start/stop/stats) and boundary/error handling.
Library          EpcSimulatorLibrary.py    base_url=http://localhost:8000
Library          Collections
Test Setup       Reset Simulator
Test Teardown    Reset Simulator

*** Variables ***
${UE_1}              1
${UE_2}              2
${BEARER_DEFAULT}    9
${BEARER_1}          1
${MIN_UE}            0
${MAX_UE}            100
${MIN_BEARER}        1
${MAX_BEARER}        9

*** Test Cases ***

Reset Clears All UEs And Bearers
    [Documentation]    After attaching two UEs and triggering reset, the simulator
    ...                should return to a default state with no UEs present.
    [Tags]    reset
    Attach UE    ${UE_1}
    Attach UE    ${UE_2}
    ${before}=    List UEs
    Length Should Be    ${before}    2
    Reset Simulator
    ${after}=    List UEs
    Length Should Be    ${after}    0

Traffic Stats Reflect Started Transfer
    [Documentation]    After starting 50 Mbps traffic on the default bearer, the stats
    ...                endpoint should report target_bps equal to 50000000.
    [Tags]    stats
    Attach UE    ${UE_1}
    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=50
    ${stats}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Should Be Equal As Integers    ${stats}[target_bps]    50000000

Attach And Detach UE
    [Documentation]    A UE can be attached and then successfully detached.
    ...                After detach it must no longer appear in the UE list.
    [Tags]    attach    detach
    Attach UE    ${UE_1}
    ${list_after_attach}=    List UEs
    Should Contain    ${list_after_attach}    ${1}
    Detach UE    ${UE_1}
    ${list_after_detach}=    List UEs
    Should Not Contain    ${list_after_detach}    ${1}

Add And Delete Bearer
    [Documentation]    A bearer can be added to an attached UE and then removed.
    ...                After deletion only the default bearer (9) should remain.
    [Tags]    bearer    add    delete
    Attach UE    ${UE_1}
    Add Bearer    ${UE_1}    ${BEARER_1}
    ${ue_after_add}=    Get UE    ${UE_1}
    Dictionary Should Contain Key      ${ue_after_add}[bearers]    1
    Delete Bearer    ${UE_1}    ${BEARER_1}
    ${ue_after_del}=    Get UE    ${UE_1}
    Dictionary Should Not Contain Key    ${ue_after_del}[bearers]    1
    Dictionary Should Contain Key        ${ue_after_del}[bearers]    9


Check Active Bearers For UE
    [Documentation]    After attach, UE should have only the default bearer (9).
    ...                After adding bearer 1, both bearers should be listed.
    [Tags]    bearer    active
    Attach UE    ${UE_1}
    ${ue}=    Get UE    ${UE_1}
    Dictionary Should Contain Key      ${ue}[bearers]    9
    Length Should Be    ${ue}[bearers]    1
    Add Bearer    ${UE_1}    ${BEARER_1}
    ${ue}=    Get UE    ${UE_1}
    Dictionary Should Contain Key      ${ue}[bearers]    1
    Dictionary Should Contain Key      ${ue}[bearers]    9
    Length Should Be    ${ue}[bearers]    2

UE State Consistency After Multiple Operations
    [Documentation]    Sprawdza czy UE poprawnie utrzymuje stan po operacjach:
    ...                attach → add bearer → start traffic
    [Tags]    state
    Attach UE    ${UE_1}
    Add Bearer    ${UE_1}    ${BEARER_1}
    Start Traffic    ${UE_1}    ${BEARER_1}    protocol=udp    mbps=10

    ${ue}=    Get UE    ${UE_1}

    Should Contain    ${ue}[bearers]    ${BEARER_DEFAULT}
    Should Contain    ${ue}[bearers]    ${BEARER_1}
    Length Should Be    ${ue}[bearers]    2

Get Nonexistent UE Should Fail
    [Documentation]    Sprawdza czy API poprawnie zwraca błąd
    ...                gdy próbujemy pobrać nieistniejące UE.
    [Tags]    nonexistent
    Run Keyword And Expect Error    *HTTPError*    Get UE    999

Traffic State Freezes After Stop
    [Documentation]    Sprawdza czy zatrzymanie traffic faktycznie zamraża jego stan:
    ...                duration i statystyki nie zmieniają się po STOP.
    [Tags]    traffic    state
    Attach UE    ${UE_1}
    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=10

    ${stats_before}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Sleep    1s

    Stop Traffic    ${UE_1}    ${BEARER_DEFAULT}

    ${stats_after_stop}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Sleep    1s

    ${stats_after_wait}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}

    Should Be Equal    ${stats_after_stop}[duration]    ${stats_after_wait}[duration]

UE Bearer Mutation During Active Traffic2
    [Documentation]    Sprawdza że system NIE pozwala modyfikować bearerów podczas aktywnego traffic
    [Tags]     active    mutation
    Attach UE    ${UE_1}
    Add Bearer    ${UE_1}    ${BEARER_1}
    Start Traffic    ${UE_1}    ${BEARER_1}    protocol=udp    mbps=20

    Run Keyword And Expect Error
    ...    *HTTPError*
    ...    Add Bearer    ${UE_1}    ${BEARER_DEFAULT}

Attach Same UE Twice
    [Documentation]    Attaching the same UE twice should return an error.
    [Tags]    attach
    Attach UE    ${UE_1}
    Run Keyword And Expect Error    *HTTPError*    Attach UE    ${UE_1}

Add Same Bearer Twice
    [Documentation]    Attaching the same Bearer twice should return an error.
    [Tags]    bearer
    Attach UE    ${UE_1}
    Add Bearer    ${UE_1}    ${BEARER_1}
    Run Keyword And Expect Error    *HTTPError*    Add Bearer    ${UE_1}    ${BEARER_1}

Start Traffic On Inactive Bearer
    [Documentation]    Starting traffic on a bearer that is not added (inactive) to the UE 
    ...                should return an error.
    [Tags]    traffic    bearer
    Attach UE    ${UE_1}
    Run Keyword And Expect Error    *HTTPError*    Start Traffic    ${UE_1}    ${BEARER_1}    protocol=udp    mbps=10

Detach Not Attached UE
    [Documentation]    Trying to detach a UE that is not attached should return an error.
    [Tags]    detach
    Run Keyword And Expect Error    *HTTPError*    Detach UE    ${UE_1}

Multiple UEs And Bearers Traffic Stats
    [Documentation]    Two UEs, each with two bearers, start traffic with different bandwidths.
    ...                Verifies that traffic statistics for each bearer are correct.
    [Tags]    traffic    bearer    stats
    Attach UE    ${UE_1}
    Attach UE    ${UE_2}
    Add Bearer    ${UE_1}    ${BEARER_1}
    Add Bearer    ${UE_2}    ${BEARER_1}
    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=10
    Start Traffic    ${UE_1}    ${BEARER_1}         protocol=udp    mbps=20
    Start Traffic    ${UE_2}    ${BEARER_DEFAULT}   protocol=udp    mbps=30
    Start Traffic    ${UE_2}    ${BEARER_1}         protocol=udp    mbps=40
    ${stats1}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    ${stats2}=    Get Traffic Stats    ${UE_1}    ${BEARER_1}
    ${stats3}=    Get Traffic Stats    ${UE_2}    ${BEARER_DEFAULT}
    ${stats4}=    Get Traffic Stats    ${UE_2}    ${BEARER_1}
    Should Be Equal As Integers    ${stats1}[target_bps]    10000000
    Should Be Equal As Integers    ${stats2}[target_bps]    20000000
    Should Be Equal As Integers    ${stats3}[target_bps]    30000000
    Should Be Equal As Integers    ${stats4}[target_bps]    40000000

Attach UEs At Boundary IDs
    [Documentation]    UE IDs have a range of (0-100),
    ...                IDs on the edges should attach correctly.
    [Tags]    attach    boundary
    Attach UE    ${MAX_UE}
    Attach UE    ${MIN_UE}
    ${ues}=    List UEs
    Length Should Be    ${ues}    2

Cannot Attach UEs Outside ID Range
    [Documentation]    UE IDs have a range of (0-100), attempting to attach
    ...                IDs outside of the range should return error.
    [Tags]    attach    boundary
    Run Keyword And Expect Error    *HTTPError*    Attach UE    ${{ ${MIN_UE} - 1 }}
    Run Keyword And Expect Error    *HTTPError*    Attach UE    ${{ ${MAX_UE} + 1 }}

Add Bearer At Boundary IDs
    [Documentation]    Bearer IDs have a range of (1-9).
    ...                IDs on the edges should attach correctly.
    ...                If one of the edge bearers is the default one, skips it.
    [Tags]    bearer    boundary
    Attach UE    ${UE_1}
    IF    ${MIN_BEARER} != ${BEARER_DEFAULT}
        Add Bearer    ${UE_1}    ${MIN_BEARER}
    END
    IF    ${MAX_BEARER} != ${BEARER_DEFAULT}
        Add Bearer    ${UE_1}    ${MAX_BEARER}
    END
    ${ue}=    Get UE    ${UE_1}
    Dictionary Should Contain Key    ${ue}[bearers]    ${MIN_BEARER}
    Dictionary Should Contain Key    ${ue}[bearers]    ${MAX_BEARER}

Cannot Add Bearer Outside ID Range
    [Documentation]    Bearer IDs have a range of (1-9), attempting to add
    ...                IDs outside of the range should return error.
    [Tags]    bearer    boundary
    Attach UE    ${UE_1}
    Run Keyword And Expect Error    *HTTPError*    Add Bearer    ${UE_1}    ${{ ${MIN_BEARER} - 1 }}
    Run Keyword And Expect Error    *HTTPError*    Add Bearer    ${UE_1}    ${{ ${MAX_BEARER} + 1 }}

Start And Stop Traffic
    [Documentation]    Traffic can be started and stopped.
    ...                After stopping duration from stats should stop increasing.
    [Tags]    traffic
    Attach UE    ${UE_1}
    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=50
    ${stop_resp}=    Stop Traffic    ${UE_1}    ${BEARER_DEFAULT}
    Dictionary Should Contain Item    ${stop_resp}    status    traffic_stopped
    ${stats_before}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Sleep    1s
    ${stats_after}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Should Be Equal    ${stats_before}[duration]    ${stats_after}[duration]

Traffic Duration Keeps Increasing
    [Documentation]    Starts traffic and verifies that the duration
    ...                from stats increases over time.
    [Tags]    traffic
    Attach UE    ${UE_1}
    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=50
    ${stats_before}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Sleep    1s
    ${stats_after}=    Get Traffic Stats    ${UE_1}    ${BEARER_DEFAULT}
    Should Be True    ${stats_after}[duration] > ${stats_before}[duration]
    Stop Traffic    ${UE_1}    ${BEARER_DEFAULT}

Start Traffic With Speed Out Of Range
    [Documentation]    Starting traffic with speed above the maximum (100 Mbps) should return an error.
    [Tags]    traffic    boundary    error
    Attach UE    ${UE_1}
    Run Keyword And Expect Error    *HTTPError*    Start Traffic    ${UE_1}    ${BEARER_DEFAULT}    protocol=udp    mbps=101
