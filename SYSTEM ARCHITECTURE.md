**System Architecture**

For each maintenance night:
1. 10 minutes before the first maintenance job runs, a scheduled task on a hosted DigitalOcean app platform instance runs udf-reset on all the devices that have their AssignedMaintDay UDF (I'll have to look up which number that is.) set to the one that matches that day (Since the first jobs tend to run around 12:15 of the next morning, it'll technically be the day after.).  That job will go ahead and reset the value of the MaintDay-WasAvailable UDF (I still need to select which number UDF I will assign that to.) to "Not Available".

I'm using the API for this step because I need the value set, even if a job can't run. 

2. A few minutes before the first maintenance job is supposed to run, a "Set UDF Value" component job will be scheduled, and it will set the MaintDay-WasAvailable UDF to "Available".  This job will be scheduled to expire within 5 minutes of starting, so that it doesn't run after a reboot or some other time.  If the first job is a reboot, you may need to schedule a greater distance between the two jobs than 5 minutes.

3. Around 10 a.m. the next morning (well after a reasonable "turn your computer on" time), a job will be scheduled to run that checks the. MaintDay-WasAvailable UDF - if it is set to "Not Available", it generates a sleep report and then runs that report through the Sandman evaluation.  The Sandman evaluation will print out a report to Standard Out for now, and will tack a brief description after the UDF.

Later I want to build a central collection/reporting system where we can see a list of which each computer's status and its history.
