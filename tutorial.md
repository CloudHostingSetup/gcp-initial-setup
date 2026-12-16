# Connect your Google Cloud project to CloudHostingSetup.com

<walkthrough-tutorial-duration duration="5"></walkthrough-tutorial-duration>

## Welcome

This short guide gives **CloudHostingSetup.com** the access it needs to build
and manage your website server in your own Google Cloud project.

It takes about 5 minutes. You'll:

1. Choose your project
2. Make sure billing is set up
3. Run one setup command

**What we can and can't see:** We get access to manage servers in this one
project. We **never** see your billing details or payment information, and
you can remove our access at any time.

Click **Start** to begin.

## Choose your project

Select the project you created for your website. If you haven't created one
yet, you can create it here.

<walkthrough-project-setup billing="true"></walkthrough-project-setup>

Click **Next** when your project is selected.

## Billing

Google charges you directly for your server. CloudHostingSetup.com never
sees your payment details.

**Already have a billing account?** You don't need to do anything here. The
setup in the next step will find it and connect it to your project for you.

**Never used Google Cloud before?** You'll need to create a billing account
first. It's where you add your credit card:

1. Open [Create a billing account](https://console.cloud.google.com/billing/create)
   (it opens in a new tab).
2. Follow Google's steps to add your payment method.
3. Come back to this tab when you're done.

Not sure? Just click **Next**. The setup will tell you if a billing account
is needed.

## Run the setup

Click the **Copy to Cloud Shell** button on the command below. It will
appear in the terminal at the bottom of the screen. Press **Enter** to run it.

```sh
bash setup.sh <walkthrough-project-id/>
```

If Google asks you to **Authorize** Cloud Shell, click **Authorize**.

If the setup asks a question (for example, which billing account to use),
type your answer in the terminal and press **Enter**.

The setup takes 1 to 3 minutes. Wait until you see **ALL DONE!** in green.

If you see **SETUP STOPPED** in red instead, take a screenshot and email it
to support@cloudhostingsetup.com.

## You're all set

<walkthrough-conclusion-trophy></walkthrough-conclusion-trophy>

CloudHostingSetup.com now has access to your project.

**Last step:** email **support@cloudhostingsetup.com** with your project ID:

**<walkthrough-project-id/>**

We'll take it from here and let you know when your server is ready.
